import 'dart:convert';
import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/transaction_model.dart';
import '../models/wallet_model.dart';

/// Indexed Hive persistence layer for wallets, transactions, funds,
/// loan collection payments, and metadata.
class StorageService {
  StorageService({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  static const String walletsBoxName = 'wallets_box';
  static const String transactionsBoxName = 'transactions_box';
  static const String fundsBoxName = 'funds_box';
  static const String loanCollectionsBoxName = 'loan_collections_box';
  static const String metaBoxName = 'meta_box';

  static const String _keyLastBackupAt = 'last_backup_at';
  static const String _keyDefaultWallet = 'default_wallet';
  static const String _keyAutoBackupEnabled = 'auto_backup_enabled';
  static const String _keySignedInEmail = 'signed_in_email';
  static const String _keyKnownPeople = 'known_people';

  final Uuid _uuid;

  late Box<WalletModel> _walletsBox;
  late Box<TransactionModel> _transactionsBox;
  late Box<FundRecord> _fundsBox;
  late Box<LoanCollectionRecord> _loanCollectionsBox;
  late Box<dynamic> _metaBox;

  bool _initialized = false;

  /// Registers Hive type adapters idempotently.
  static void registerAdapters() {
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(WalletTypeAdapter());
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(WalletModelAdapter());
    if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(ExpenseTypeAdapter());
    if (!Hive.isAdapterRegistered(3)) {
      Hive.registerAdapter(TransactionModelAdapter());
    }
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(FundRecordAdapter());
    if (!Hive.isAdapterRegistered(5)) {
      Hive.registerAdapter(LoanCollectionRecordAdapter());
    }
  }

  /// Initializes Hive and opens all boxes.
  /// Pass [testPath] in unit/widget tests to avoid platform channel calls.
  Future<void> init({String? testPath}) async {
    if (_initialized) return;

    if (testPath != null) {
      Hive.init(testPath);
    } else {
      await Hive.initFlutter();
    }

    registerAdapters();

    _walletsBox = await Hive.openBox<WalletModel>(walletsBoxName);
    _transactionsBox = await Hive.openBox<TransactionModel>(transactionsBoxName);
    _fundsBox = await Hive.openBox<FundRecord>(fundsBoxName);
    _loanCollectionsBox =
        await Hive.openBox<LoanCollectionRecord>(loanCollectionsBoxName);
    _metaBox = await Hive.openBox<dynamic>(metaBoxName);

    await _ensureDefaultWallets();
    _initialized = true;
  }

  Future<void> _ensureDefaultWallets() async {
    final now = DateTime.now();
    for (final type in WalletType.values) {
      if (!_walletsBox.containsKey(type.key)) {
        await _walletsBox.put(
          type.key,
          WalletModel(
            type: type,
            balance: 0.0,
            totalAdded: 0.0,
            updatedAt: now,
          ),
        );
      }
    }
  }

  /// Closes all Hive boxes cleanly (useful in background isolates and tests).
  Future<void> close() async {
    if (!_initialized) return;
    await _walletsBox.close();
    await _transactionsBox.close();
    await _fundsBox.close();
    await _loanCollectionsBox.close();
    await _metaBox.close();
    _initialized = false;
  }

  /// Returns all 3 wallets in consistent display order.
  List<WalletModel> getAllWallets() {
    return WalletType.values.map((type) {
      return _walletsBox.get(type.key) ??
          WalletModel(
            type: type,
            balance: 0.0,
            totalAdded: 0.0,
            updatedAt: DateTime.now(),
          );
    }).toList(growable: false);
  }

  /// Returns all transactions sorted newest-first.
  List<TransactionModel> getAllTransactions() {
    final list = _transactionsBox.values.toList(growable: false);
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// Returns all fund addition records sorted newest-first.
  List<FundRecord> getAllFundRecords() {
    final list = _fundsBox.values.toList(growable: false);
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// Returns all loan collection payments sorted newest-first.
  List<LoanCollectionRecord> getAllLoanCollections() {
    final list = _loanCollectionsBox.values.toList(growable: false);
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  /// Adds funds (starting balance or top-up) to [walletType].
  Future<FundRecord> addFunds({
    required WalletType walletType,
    required double amount,
    String? note,
    DateTime? dateTime,
  }) async {
    final now = dateTime ?? DateTime.now();
    final wallet = _walletsBox.get(walletType.key) ??
        WalletModel(
          type: walletType,
          balance: 0.0,
          totalAdded: 0.0,
          updatedAt: now,
        );

    await _walletsBox.put(
      walletType.key,
      wallet.copyWith(
        balance: wallet.balance + amount,
        totalAdded: wallet.totalAdded + amount,
        updatedAt: now,
      ),
    );

    final record = FundRecord(
      id: _uuid.v4(),
      walletType: walletType,
      amount: amount,
      dateTime: now,
      note: (note != null && note.trim().isNotEmpty) ? note.trim() : null,
    );
    await _fundsBox.put(record.id, record);
    return record;
  }

  /// Adds a single transaction and deducts its amount from its wallet.
  Future<TransactionModel> addTransaction({
    required double amount,
    required String title,
    required WalletType walletType,
    required ExpenseType expenseType,
    String? personName,
    DateTime? dateTime,
    String? id,
  }) async {
    final cleanPerson = (personName != null && personName.trim().isNotEmpty)
        ? personName.trim()
        : null;
    final storedPerson = (expenseType == ExpenseType.loan ||
            expenseType == ExpenseType.others)
        ? cleanPerson
        : null;

    final tx = TransactionModel(
      id: id ?? _uuid.v4(),
      amount: amount,
      title: title.trim(),
      walletType: walletType,
      dateTime: dateTime ?? DateTime.now(),
      expenseType: expenseType,
      personName: storedPerson,
      isSettled: false,
    );

    await _transactionsBox.put(tx.id, tx);
    await _adjustWalletBalance(tx.walletType, -tx.amount);

    if (tx.expenseType == ExpenseType.loan && tx.personName != null) {
      await _rememberPerson(tx.personName!);
    }

    return tx;
  }

  /// Adds multiple transactions in one batch.
  Future<List<TransactionModel>> addTransactionsBatch(
    List<TransactionModel> drafts,
  ) async {
    final saved = <TransactionModel>[];
    for (final draft in drafts) {
      final tx = await addTransaction(
        id: draft.id.isEmpty ? null : draft.id,
        amount: draft.amount,
        title: draft.title,
        walletType: draft.walletType,
        expenseType: draft.expenseType,
        personName: draft.personName,
        dateTime: draft.dateTime,
      );
      saved.add(tx);
    }
    return saved;
  }

  /// Deletes a transaction and reverses its net wallet effect.
  Future<TransactionModel?> deleteTransaction(String id) async {
    final existing = _transactionsBox.get(id);
    if (existing == null) return null;

    await _transactionsBox.delete(id);
    await _adjustWalletBalance(existing.walletType, existing.amount);

    if (existing.isSettled && existing.settledWalletType != null) {
      await _adjustWalletBalance(
        existing.settledWalletType!,
        -existing.amount,
      );
    }
    return existing;
  }

  /// Re-inserts a previously deleted transaction (e.g. Undo snackbar).
  Future<void> restoreTransaction(TransactionModel tx) async {
    await _transactionsBox.put(tx.id, tx);
    await _adjustWalletBalance(tx.walletType, -tx.amount);
    if (tx.isSettled && tx.settledWalletType != null) {
      await _adjustWalletBalance(tx.settledWalletType!, tx.amount);
    }
  }

  /// Records a partial or full loan repayment (`تحصيل`) from [personName] into
  /// [receivingWallet], crediting the wallet balance WITHOUT inflating [WalletModel.totalAdded].
  Future<LoanCollectionRecord> collectLoanPayment({
    required String personName,
    required double amount,
    required WalletType receivingWallet,
    String? note,
    DateTime? dateTime,
    String? id,
  }) async {
    final cleanPerson = personName.trim().isEmpty
        ? 'شخص غير محدد'
        : personName.trim();
    final cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;

    final record = LoanCollectionRecord(
      id: id ?? _uuid.v4(),
      personName: cleanPerson,
      amount: amount,
      walletType: receivingWallet,
      dateTime: dateTime ?? DateTime.now(),
      note: cleanNote,
    );

    await _loanCollectionsBox.put(record.id, record);
    await _adjustWalletBalance(receivingWallet, amount);
    await _rememberPerson(cleanPerson);
    return record;
  }

  /// Deletes a loan collection record and reverses its wallet credit.
  Future<LoanCollectionRecord?> deleteLoanCollection(String id) async {
    final existing = _loanCollectionsBox.get(id);
    if (existing == null) return null;

    await _loanCollectionsBox.delete(id);
    await _adjustWalletBalance(existing.walletType, -existing.amount);
    return existing;
  }

  /// Restores a previously deleted loan collection record.
  Future<void> restoreLoanCollection(LoanCollectionRecord record) async {
    await _loanCollectionsBox.put(record.id, record);
    await _adjustWalletBalance(record.walletType, record.amount);
  }

  Future<void> _adjustWalletBalance(WalletType type, double delta) async {
    final now = DateTime.now();
    final wallet = _walletsBox.get(type.key) ??
        WalletModel(
          type: type,
          balance: 0.0,
          totalAdded: 0.0,
          updatedAt: now,
        );
    await _walletsBox.put(
      type.key,
      wallet.copyWith(
        balance: wallet.balance + delta,
        updatedAt: now,
      ),
    );
  }

  Future<void> _rememberPerson(String name) async {
    final current = List<String>.from(knownPeople);
    current.removeWhere((p) => p == name);
    current.insert(0, name);
    if (current.length > 20) {
      current.removeRange(20, current.length);
    }
    await _metaBox.put(_keyKnownPeople, current);
  }

  List<String> get knownPeople {
    final raw = _metaBox.get(_keyKnownPeople);
    if (raw is List) {
      return raw.whereType<String>().toList(growable: false);
    }
    return const <String>[];
  }

  DateTime? get lastBackupAt {
    final raw = _metaBox.get(_keyLastBackupAt) as String?;
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> setLastBackupAt(DateTime? dt) async {
    if (dt == null) {
      await _metaBox.delete(_keyLastBackupAt);
    } else {
      await _metaBox.put(_keyLastBackupAt, dt.toIso8601String());
    }
  }

  WalletType get defaultWallet {
    final raw = _metaBox.get(_keyDefaultWallet) as String?;
    return WalletTypeX.fromKey(raw);
  }

  Future<void> setDefaultWallet(WalletType wallet) async {
    await _metaBox.put(_keyDefaultWallet, wallet.name);
  }

  bool get autoBackupEnabled {
    return _metaBox.get(_keyAutoBackupEnabled, defaultValue: true) as bool;
  }

  Future<void> setAutoBackupEnabled(bool enabled) async {
    await _metaBox.put(_keyAutoBackupEnabled, enabled);
  }

  String? get signedInEmail => _metaBox.get(_keySignedInEmail) as String?;

  Future<void> setSignedInEmail(String? email) async {
    if (email == null || email.isEmpty) {
      await _metaBox.delete(_keySignedInEmail);
    } else {
      await _metaBox.put(_keySignedInEmail, email);
    }
  }

  bool get hasAnyLocalData {
    if (_transactionsBox.isNotEmpty ||
        _fundsBox.isNotEmpty ||
        _loanCollectionsBox.isNotEmpty) {
      return true;
    }
    for (final w in getAllWallets()) {
      if (w.balance != 0 || w.totalAdded != 0) return true;
    }
    return false;
  }

  /// Exports all application state into a JSON-encodable map.
  Map<String, dynamic> exportBackupPayload() {
    return <String, dynamic>{
      'schemaVersion': 2,
      'app': 'hesabaty',
      'exportedAt': DateTime.now().toIso8601String(),
      'defaultWallet': defaultWallet.name,
      'knownPeople': knownPeople,
      'wallets': getAllWallets().map((w) => w.toJson()).toList(),
      'transactions': getAllTransactions().map((t) => t.toJson()).toList(),
      'funds': getAllFundRecords().map((f) => f.toJson()).toList(),
      'loanCollections':
          getAllLoanCollections().map((c) => c.toJson()).toList(),
    };
  }

  /// Serializes and GZip-compresses the backup payload for Google Drive `hesabaty_backup.json`.
  List<int> exportCompressedBackupBytes() {
    final jsonString = jsonEncode(exportBackupPayload());
    return gzip.encode(utf8.encode(jsonString));
  }

  /// Restores wallets, transactions, funds, loan collections, and metadata
  /// from GZip or plain UTF-8 JSON bytes (backward-compatible with v1.0.0 backups).
  Future<void> importBackupBytes(List<int> bytes) async {
    if (bytes.isEmpty) {
      throw const FormatException('ملف النسخة الاحتياطية فارغ');
    }

    final isGzip = bytes.length >= 2 && bytes[0] == 0x1F && bytes[1] == 0x8B;
    final rawBytes = isGzip ? gzip.decode(bytes) : bytes;
    final decoded = jsonDecode(utf8.decode(rawBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('صيغة النسخة الاحتياطية غير صالحة');
    }

    final walletsRaw = decoded['wallets'] as List<dynamic>? ?? const [];
    final txRaw = decoded['transactions'] as List<dynamic>? ?? const [];
    final fundsRaw = decoded['funds'] as List<dynamic>? ?? const [];
    final collectionsRaw =
        decoded['loanCollections'] as List<dynamic>? ?? const [];
    final peopleRaw = decoded['knownPeople'] as List<dynamic>? ?? const [];
    final defaultWalletStr = decoded['defaultWallet'] as String?;

    await _walletsBox.clear();
    for (final item in walletsRaw) {
      if (item is Map<String, dynamic>) {
        final w = WalletModel.fromJson(item);
        await _walletsBox.put(w.type.key, w);
      }
    }
    await _ensureDefaultWallets();

    await _transactionsBox.clear();
    for (final item in txRaw) {
      if (item is Map<String, dynamic>) {
        final tx = TransactionModel.fromJson(item);
        if (tx.id.isNotEmpty) {
          await _transactionsBox.put(tx.id, tx);
        }
      }
    }

    await _fundsBox.clear();
    for (final item in fundsRaw) {
      if (item is Map<String, dynamic>) {
        final f = FundRecord.fromJson(item);
        if (f.id.isNotEmpty) {
          await _fundsBox.put(f.id, f);
        }
      }
    }

    await _loanCollectionsBox.clear();
    for (final item in collectionsRaw) {
      if (item is Map<String, dynamic>) {
        final c = LoanCollectionRecord.fromJson(item);
        if (c.id.isNotEmpty) {
          await _loanCollectionsBox.put(c.id, c);
        }
      }
    }

    final people = peopleRaw.whereType<String>().toList(growable: false);
    await _metaBox.put(_keyKnownPeople, people);

    if (defaultWalletStr != null) {
      await setDefaultWallet(WalletTypeX.fromKey(defaultWalletStr));
    }
    await setLastBackupAt(DateTime.now());
  }
}
