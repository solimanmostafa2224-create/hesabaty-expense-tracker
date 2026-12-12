import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../services/backup_service.dart';
import '../services/storage_service.dart';
import '../services/voice_parser_service.dart';

/// Period filter options for the summary screen.
enum SummaryPeriod {
  today,
  thisWeek,
  thisMonth,
  custom,
}

/// Summary totals for a given date range.
@immutable
class PeriodSummary {
  const PeriodSummary({
    required this.personalTotal,
    required this.purePersonalTotal,
    required this.othersTotal,
    required this.loansTotal,
    required this.charityTotal,
    required this.remainingBalance,
    required this.items,
  });

  /// Combined regular spending scope (`personal` + `others`), excluding `loan` and `charity`.
  final double personalTotal;
  final double purePersonalTotal;
  final double othersTotal;
  final double loansTotal;
  final double charityTotal;
  final double remainingBalance;
  final List<TransactionModel> items;
}

/// Kind of entry in a person's lending & collection history.
enum LedgerEntryKind {
  loan,
  collection,
}

/// Unified chronological entry in a person's loan ledger.
@immutable
class PersonLedgerEntry {
  const PersonLedgerEntry({
    required this.id,
    required this.kind,
    required this.amount,
    required this.walletType,
    required this.dateTime,
    required this.title,
    this.note,
    this.collectionRecord,
    this.loanTransaction,
  });

  final String id;
  final LedgerEntryKind kind;
  final double amount;
  final WalletType walletType;
  final DateTime dateTime;
  final String title;
  final String? note;
  final LoanCollectionRecord? collectionRecord;
  final TransactionModel? loanTransaction;
}

/// Aggregated lending & partial collection state for one person.
@immutable
class PersonLoanAccount {
  const PersonLoanAccount({
    required this.personName,
    required this.totalLent,
    required this.totalCollected,
    required this.remainingBalance,
    required this.history,
    required this.latestActivityAt,
  });

  final String personName;
  final double totalLent;
  final double totalCollected;
  final double remainingBalance;
  final List<PersonLedgerEntry> history;
  final DateTime latestActivityAt;

  bool get isFullySettled => remainingBalance <= 0.005 && totalLent > 0;

  double get progressRatio =>
      totalLent <= 0 ? 0.0 : (totalCollected / totalLent).clamp(0.0, 1.0);
}

/// Immutable state snapshot exposed by [HesabatyNotifier].
@immutable
class HesabatyState {
  const HesabatyState({
    required this.wallets,
    required this.transactions,
    required this.funds,
    required this.loanCollections,
    required this.knownPeople,
    required this.defaultWallet,
    required this.autoBackupEnabled,
    this.lastBackupAt,
    this.signedInEmail,
    this.isSyncing = false,
  });

  final List<WalletModel> wallets;
  final List<TransactionModel> transactions;
  final List<FundRecord> funds;
  final List<LoanCollectionRecord> loanCollections;
  final List<String> knownPeople;
  final WalletType defaultWallet;
  final bool autoBackupEnabled;
  final DateTime? lastBackupAt;
  final String? signedInEmail;
  final bool isSyncing;

  double get totalBalance =>
      wallets.fold<double>(0.0, (sum, w) => sum + w.balance);

  double get totalAddedFunds =>
      wallets.fold<double>(0.0, (sum, w) => sum + w.totalAdded);

  WalletModel walletFor(WalletType type) {
    return wallets.firstWhere(
      (w) => w.type == type,
      orElse: () => WalletModel(
        type: type,
        balance: 0.0,
        totalAdded: 0.0,
        updatedAt: DateTime.now(),
      ),
    );
  }

  /// All lending accounts aggregated by person (`ExpenseType.loan` + `loanCollections`).
  List<PersonLoanAccount> get allPersonLoanAccounts {
    final lentMap = <String, double>{};
    final collectedMap = <String, double>{};
    final historyMap = <String, List<PersonLedgerEntry>>{};
    final latestMap = <String, DateTime>{};

    void touchLatest(String key, DateTime dt) {
      final prev = latestMap[key];
      if (prev == null || dt.isAfter(prev)) {
        latestMap[key] = dt;
      }
    }

    for (final tx in transactions) {
      if (tx.expenseType != ExpenseType.loan) continue;
      final name = (tx.personName != null && tx.personName!.trim().isNotEmpty)
          ? tx.personName!.trim()
          : 'شخص غير محدد';
      lentMap[name] = (lentMap[name] ?? 0.0) + tx.amount;
      touchLatest(name, tx.dateTime);
      historyMap.putIfAbsent(name, () => <PersonLedgerEntry>[]).add(
            PersonLedgerEntry(
              id: tx.id,
              kind: LedgerEntryKind.loan,
              amount: tx.amount,
              walletType: tx.walletType,
              dateTime: tx.dateTime,
              title: tx.title,
              loanTransaction: tx,
            ),
          );

      // Legacy v1.0.0 full-settled flag support if ever present on a loan.
      if (tx.isSettled) {
        final settledTime = tx.settledAt ?? tx.dateTime;
        collectedMap[name] = (collectedMap[name] ?? 0.0) + tx.amount;
        touchLatest(name, settledTime);
        historyMap[name]!.add(
          PersonLedgerEntry(
            id: '${tx.id}_settled',
            kind: LedgerEntryKind.collection,
            amount: tx.amount,
            walletType: tx.settledWalletType ?? tx.walletType,
            dateTime: settledTime,
            title: 'تحصيل سلفة',
          ),
        );
      }
    }

    for (final col in loanCollections) {
      final name = col.personName.trim().isEmpty
          ? 'شخص غير محدد'
          : col.personName.trim();
      collectedMap[name] = (collectedMap[name] ?? 0.0) + col.amount;
      touchLatest(name, col.dateTime);
      historyMap.putIfAbsent(name, () => <PersonLedgerEntry>[]).add(
            PersonLedgerEntry(
              id: col.id,
              kind: LedgerEntryKind.collection,
              amount: col.amount,
              walletType: col.walletType,
              dateTime: col.dateTime,
              title: 'تحصيل دفعة',
              note: col.note,
              collectionRecord: col,
            ),
          );
    }

    final accounts = <PersonLoanAccount>[];
    for (final name in historyMap.keys) {
      final totalLent = lentMap[name] ?? 0.0;
      final totalCollected = collectedMap[name] ?? 0.0;
      final rawRemaining = totalLent - totalCollected;
      final remaining = rawRemaining <= 0.005 ? 0.0 : rawRemaining;

      final entries = historyMap[name]!
        ..sort((a, b) => b.dateTime.compareTo(a.dateTime));

      accounts.add(
        PersonLoanAccount(
          personName: name,
          totalLent: totalLent,
          totalCollected: totalCollected,
          remainingBalance: remaining,
          history: List<PersonLedgerEntry>.unmodifiable(entries),
          latestActivityAt: latestMap[name] ?? DateTime.now(),
        ),
      );
    }
    return accounts;
  }

  /// People who currently owe money (`remainingBalance > 0`), sorted highest owed first.
  List<PersonLoanAccount> get activeLoanAccounts {
    final active = allPersonLoanAccounts
        .where((a) => !a.isFullySettled && a.remainingBalance > 0)
        .toList();
    active.sort((a, b) => b.remainingBalance.compareTo(a.remainingBalance));
    return active;
  }

  /// People whose loans are completely settled (`0 ج.م` remaining), newest settled first.
  List<PersonLoanAccount> get settledLoanAccounts {
    final settled =
        allPersonLoanAccounts.where((a) => a.isFullySettled).toList();
    settled.sort((a, b) => b.latestActivityAt.compareTo(a.latestActivityAt));
    return settled;
  }

  double get totalReceivables =>
      activeLoanAccounts.fold<double>(0.0, (sum, a) => sum + a.remainingBalance);

  int get activeDebtorsCount => activeLoanAccounts.length;

  /// Lookup remaining balance for a specific person name (0 if none).
  double remainingBalanceForPerson(String? personName) {
    if (personName == null || personName.trim().isEmpty) return 0.0;
    final clean = personName.trim();
    for (final account in activeLoanAccounts) {
      if (account.personName == clean) return account.remainingBalance;
    }
    return 0.0;
  }

  /// Computes personal spending (`personal + others`), loans (`loan`),
  /// charity (`charity`), and remaining balance for `[start, end]`.
  PeriodSummary summaryForRange(DateTime start, DateTime end) {
    final items = transactions.where((tx) {
      return !tx.dateTime.isBefore(start) && !tx.dateTime.isAfter(end);
    }).toList(growable: false);

    var purePersonal = 0.0;
    var others = 0.0;
    var loans = 0.0;
    var charity = 0.0;

    for (final tx in items) {
      switch (tx.expenseType) {
        case ExpenseType.personal:
          purePersonal += tx.amount;
        case ExpenseType.others:
          others += tx.amount;
        case ExpenseType.loan:
          loans += tx.amount;
        case ExpenseType.charity:
          charity += tx.amount;
      }
    }

    return PeriodSummary(
      personalTotal: purePersonal + others,
      purePersonalTotal: purePersonal,
      othersTotal: others,
      loansTotal: loans,
      charityTotal: charity,
      remainingBalance: totalBalance,
      items: items,
    );
  }

  HesabatyState copyWith({
    List<WalletModel>? wallets,
    List<TransactionModel>? transactions,
    List<FundRecord>? funds,
    List<LoanCollectionRecord>? loanCollections,
    List<String>? knownPeople,
    WalletType? defaultWallet,
    bool? autoBackupEnabled,
    DateTime? lastBackupAt,
    bool clearLastBackupAt = false,
    String? signedInEmail,
    bool clearSignedInEmail = false,
    bool? isSyncing,
  }) {
    return HesabatyState(
      wallets: wallets ?? this.wallets,
      transactions: transactions ?? this.transactions,
      funds: funds ?? this.funds,
      loanCollections: loanCollections ?? this.loanCollections,
      knownPeople: knownPeople ?? this.knownPeople,
      defaultWallet: defaultWallet ?? this.defaultWallet,
      autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
      lastBackupAt:
          clearLastBackupAt ? null : (lastBackupAt ?? this.lastBackupAt),
      signedInEmail:
          clearSignedInEmail ? null : (signedInEmail ?? this.signedInEmail),
      isSyncing: isSyncing ?? this.isSyncing,
    );
  }
}

final storageServiceProvider = Provider<StorageService>((ref) {
  throw UnimplementedError('storageServiceProvider must be overridden in main');
});

final backupServiceProvider = Provider<BackupService>((ref) {
  final storage = ref.watch(storageServiceProvider);
  return BackupService(storage);
});

final hesabatyProvider =
    NotifierProvider<HesabatyNotifier, HesabatyState>(HesabatyNotifier.new);

class HesabatyNotifier extends Notifier<HesabatyState> {
  StorageService get _storage => ref.read(storageServiceProvider);
  BackupService get _backup => ref.read(backupServiceProvider);

  @override
  HesabatyState build() {
    return _readFromStorage();
  }

  HesabatyState _readFromStorage({bool isSyncing = false}) {
    return HesabatyState(
      wallets: _storage.getAllWallets(),
      transactions: _storage.getAllTransactions(),
      funds: _storage.getAllFundRecords(),
      loanCollections: _storage.getAllLoanCollections(),
      knownPeople: _storage.knownPeople,
      defaultWallet: _storage.defaultWallet,
      autoBackupEnabled: _storage.autoBackupEnabled,
      lastBackupAt: _storage.lastBackupAt,
      signedInEmail: _storage.signedInEmail,
      isSyncing: isSyncing,
    );
  }

  void refresh() {
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<void> addFunds({
    required WalletType walletType,
    required double amount,
    String? note,
  }) async {
    await _storage.addFunds(
      walletType: walletType,
      amount: amount,
      note: note,
    );
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<TransactionModel> addTransaction({
    required double amount,
    required String title,
    required WalletType walletType,
    required ExpenseType expenseType,
    String? personName,
    DateTime? dateTime,
  }) async {
    final tx = await _storage.addTransaction(
      amount: amount,
      title: title,
      walletType: walletType,
      expenseType: expenseType,
      personName: personName,
      dateTime: dateTime,
    );
    state = _readFromStorage(isSyncing: state.isSyncing);
    return tx;
  }

  Future<void> addParsedDrafts(List<ParsedExpenseDraft> drafts) async {
    final now = DateTime.now();
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      final timestamp = now.add(Duration(milliseconds: i));
      if (d.isCollection) {
        await _storage.collectLoanPayment(
          personName: d.personName ?? 'شخص غير محدد',
          amount: d.amount,
          receivingWallet: d.walletType,
          note: d.title.isEmpty ? null : d.title,
          dateTime: timestamp,
        );
      } else {
        await _storage.addTransaction(
          amount: d.amount,
          title: d.title,
          walletType: d.walletType,
          expenseType: d.expenseType,
          personName: d.personName,
          dateTime: timestamp,
        );
      }
    }
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<TransactionModel?> deleteTransaction(String id) async {
    final removed = await _storage.deleteTransaction(id);
    state = _readFromStorage(isSyncing: state.isSyncing);
    return removed;
  }

  Future<void> restoreTransaction(TransactionModel tx) async {
    await _storage.restoreTransaction(tx);
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<LoanCollectionRecord> collectLoanPayment({
    required String personName,
    required double amount,
    required WalletType receivingWallet,
    String? note,
  }) async {
    final record = await _storage.collectLoanPayment(
      personName: personName,
      amount: amount,
      receivingWallet: receivingWallet,
      note: note,
    );
    state = _readFromStorage(isSyncing: state.isSyncing);
    return record;
  }

  Future<LoanCollectionRecord?> deleteLoanCollection(String id) async {
    final removed = await _storage.deleteLoanCollection(id);
    state = _readFromStorage(isSyncing: state.isSyncing);
    return removed;
  }

  Future<void> restoreLoanCollection(LoanCollectionRecord record) async {
    await _storage.restoreLoanCollection(record);
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<void> setDefaultWallet(WalletType wallet) async {
    await _storage.setDefaultWallet(wallet);
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<void> setAutoBackupEnabled(bool enabled) async {
    await _storage.setAutoBackupEnabled(enabled);
    if (enabled && state.signedInEmail != null) {
      await _backup.scheduleDailyAutoBackup();
    } else if (!enabled) {
      await _backup.cancelAutoBackup();
    }
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<SignInBackupCheckResult> signInWithGoogle() async {
    state = state.copyWith(isSyncing: true);
    try {
      final res = await _backup.signInAndCheckBackup();
      state = _readFromStorage(isSyncing: false);
      return res;
    } catch (_) {
      state = _readFromStorage(isSyncing: false);
      rethrow;
    }
  }

  Future<void> signOutGoogle() async {
    state = state.copyWith(isSyncing: true);
    await _backup.signOut();
    state = _readFromStorage(isSyncing: false);
  }

  Future<BackupOperationResult> backupNow() async {
    state = state.copyWith(isSyncing: true);
    final res = await _backup.backupNow();
    state = _readFromStorage(isSyncing: false);
    return res;
  }

  Future<BackupOperationResult> restoreFromDrive() async {
    state = state.copyWith(isSyncing: true);
    final res = await _backup.restoreFromDrive();
    state = _readFromStorage(isSyncing: false);
    return res;
  }
}
