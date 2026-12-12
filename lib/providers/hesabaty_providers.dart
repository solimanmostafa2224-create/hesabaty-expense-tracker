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
    required this.othersTotal,
    required this.charityTotal,
    required this.remainingBalance,
    required this.items,
  });

  final double personalTotal;
  final double othersTotal;
  final double charityTotal;
  final double remainingBalance;
  final List<TransactionModel> items;
}

/// Grouped IOU items for a single person.
@immutable
class PersonIouGroup {
  const PersonIouGroup({
    required this.personName,
    required this.items,
    required this.totalOwed,
  });

  final String personName;
  final List<TransactionModel> items;
  final double totalOwed;
}

/// Immutable state snapshot exposed by [HesabatyNotifier].
@immutable
class HesabatyState {
  const HesabatyState({
    required this.wallets,
    required this.transactions,
    required this.funds,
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

  /// Active unsettled IOUs marked as [ExpenseType.others].
  List<TransactionModel> get unsettledIous => transactions
      .where((t) => t.expenseType == ExpenseType.others && !t.isSettled)
      .toList(growable: false);

  /// Settled IOUs history.
  List<TransactionModel> get settledIous => transactions
      .where((t) => t.expenseType == ExpenseType.others && t.isSettled)
      .toList(growable: false);

  double get totalReceivables =>
      unsettledIous.fold<double>(0.0, (sum, t) => sum + t.amount);

  /// Unsettled IOUs grouped by person name, sorted by highest owed.
  List<PersonIouGroup> get iousGroupedByPerson {
    final grouped = <String, List<TransactionModel>>{};
    for (final tx in unsettledIous) {
      final name = (tx.personName != null && tx.personName!.trim().isNotEmpty)
          ? tx.personName!.trim()
          : 'شخص غير محدد';
      grouped.putIfAbsent(name, () => <TransactionModel>[]).add(tx);
    }

    final result = grouped.entries.map((entry) {
      final total = entry.value.fold<double>(0.0, (sum, t) => sum + t.amount);
      return PersonIouGroup(
        personName: entry.key,
        items: entry.value,
        totalOwed: total,
      );
    }).toList();

    result.sort((a, b) => b.totalOwed.compareTo(a.totalOwed));
    return result;
  }

  /// Computes personal, others, charity, and remaining balance for `[start, end]`.
  PeriodSummary summaryForRange(DateTime start, DateTime end) {
    final items = transactions.where((tx) {
      return !tx.dateTime.isBefore(start) && !tx.dateTime.isAfter(end);
    }).toList(growable: false);

    var personal = 0.0;
    var others = 0.0;
    var charity = 0.0;

    for (final tx in items) {
      switch (tx.expenseType) {
        case ExpenseType.personal:
          personal += tx.amount;
        case ExpenseType.others:
          others += tx.amount;
        case ExpenseType.charity:
          charity += tx.amount;
      }
    }

    return PeriodSummary(
      personalTotal: personal,
      othersTotal: others,
      charityTotal: charity,
      remainingBalance: totalBalance,
      items: items,
    );
  }

  HesabatyState copyWith({
    List<WalletModel>? wallets,
    List<TransactionModel>? transactions,
    List<FundRecord>? funds,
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
      await _storage.addTransaction(
        amount: d.amount,
        title: d.title,
        walletType: d.walletType,
        expenseType: d.expenseType,
        personName: d.personName,
        dateTime: now.add(Duration(milliseconds: i)),
      );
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

  Future<void> settleIou(String transactionId, WalletType receivingWallet) async {
    await _storage.settleIou(transactionId, receivingWallet);
    state = _readFromStorage(isSyncing: state.isSyncing);
  }

  Future<double> settleAllForPerson(
    String personName,
    WalletType receivingWallet,
  ) async {
    final total = await _storage.settleAllForPerson(personName, receivingWallet);
    state = _readFromStorage(isSyncing: state.isSyncing);
    return total;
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
