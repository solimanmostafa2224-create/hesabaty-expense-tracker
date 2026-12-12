import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hesabaty/main.dart';
import 'package:hesabaty/models/transaction_model.dart';
import 'package:hesabaty/models/wallet_model.dart';
import 'package:hesabaty/providers/hesabaty_providers.dart';
import 'package:hesabaty/services/storage_service.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryStorageService implements StorageService {
  final Map<WalletType, WalletModel> _wallets = <WalletType, WalletModel>{
    for (final t in WalletType.values)
      t: WalletModel(
        type: t,
        balance: 0.0,
        totalAdded: 0.0,
        updatedAt: DateTime.now(),
      ),
  };
  final Map<String, TransactionModel> _transactions =
      <String, TransactionModel>{};
  final List<FundRecord> _funds = <FundRecord>[];
  final Map<String, LoanCollectionRecord> _collections =
      <String, LoanCollectionRecord>{};
  final List<String> _people = <String>[];

  WalletType _defaultWallet = WalletType.cash;
  bool _autoBackupEnabled = true;
  DateTime? _lastBackupAt;
  String? _signedInEmail;
  int _seq = 0;

  @override
  Future<void> init({String? testPath}) async {}

  @override
  Future<void> close() async {}

  @override
  List<WalletModel> getAllWallets() =>
      WalletType.values.map((t) => _wallets[t]!).toList(growable: false);

  @override
  List<TransactionModel> getAllTransactions() {
    final list = _transactions.values.toList(growable: false);
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  @override
  List<FundRecord> getAllFundRecords() => List<FundRecord>.unmodifiable(_funds);

  @override
  List<LoanCollectionRecord> getAllLoanCollections() {
    final list = _collections.values.toList(growable: false);
    list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    return list;
  }

  @override
  Future<FundRecord> addFunds({
    required WalletType walletType,
    required double amount,
    String? note,
    DateTime? dateTime,
  }) async {
    final now = dateTime ?? DateTime.now();
    final w = _wallets[walletType]!;
    _wallets[walletType] = w.copyWith(
      balance: w.balance + amount,
      totalAdded: w.totalAdded + amount,
      updatedAt: now,
    );
    final rec = FundRecord(
      id: 'fund_${++_seq}',
      walletType: walletType,
      amount: amount,
      dateTime: now,
      note: note,
    );
    _funds.insert(0, rec);
    return rec;
  }

  @override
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
    final tx = TransactionModel(
      id: id ?? 'tx_${++_seq}',
      amount: amount,
      title: title.trim(),
      walletType: walletType,
      dateTime: dateTime ?? DateTime.now(),
      expenseType: expenseType,
      personName: (expenseType == ExpenseType.loan ||
              expenseType == ExpenseType.others)
          ? cleanPerson
          : null,
    );
    _transactions[tx.id] = tx;
    final w = _wallets[walletType]!;
    _wallets[walletType] = w.copyWith(balance: w.balance - amount);
    if (expenseType == ExpenseType.loan && cleanPerson != null) {
      _people.remove(cleanPerson);
      _people.insert(0, cleanPerson);
    }
    return tx;
  }

  @override
  Future<List<TransactionModel>> addTransactionsBatch(
    List<TransactionModel> drafts,
  ) async {
    final out = <TransactionModel>[];
    for (final d in drafts) {
      out.add(
        await addTransaction(
          amount: d.amount,
          title: d.title,
          walletType: d.walletType,
          expenseType: d.expenseType,
          personName: d.personName,
          dateTime: d.dateTime,
        ),
      );
    }
    return out;
  }

  @override
  Future<TransactionModel?> deleteTransaction(String id) async {
    final removed = _transactions.remove(id);
    if (removed == null) return null;
    final w = _wallets[removed.walletType]!;
    _wallets[removed.walletType] =
        w.copyWith(balance: w.balance + removed.amount);
    return removed;
  }

  @override
  Future<void> restoreTransaction(TransactionModel tx) async {
    _transactions[tx.id] = tx;
    final w = _wallets[tx.walletType]!;
    _wallets[tx.walletType] = w.copyWith(balance: w.balance - tx.amount);
  }

  @override
  Future<LoanCollectionRecord> collectLoanPayment({
    required String personName,
    required double amount,
    required WalletType receivingWallet,
    String? note,
    DateTime? dateTime,
    String? id,
  }) async {
    final cleanNote =
        (note != null && note.trim().isNotEmpty) ? note.trim() : null;
    final rec = LoanCollectionRecord(
      id: id ?? 'col_${++_seq}',
      personName: personName.trim(),
      amount: amount,
      walletType: receivingWallet,
      dateTime: dateTime ?? DateTime.now(),
      note: cleanNote,
    );
    _collections[rec.id] = rec;
    final w = _wallets[receivingWallet]!;
    _wallets[receivingWallet] = w.copyWith(balance: w.balance + amount);
    return rec;
  }

  @override
  Future<LoanCollectionRecord?> deleteLoanCollection(String id) async {
    final removed = _collections.remove(id);
    if (removed == null) return null;
    final w = _wallets[removed.walletType]!;
    _wallets[removed.walletType] =
        w.copyWith(balance: w.balance - removed.amount);
    return removed;
  }

  @override
  Future<void> restoreLoanCollection(LoanCollectionRecord record) async {
    _collections[record.id] = record;
    final w = _wallets[record.walletType]!;
    _wallets[record.walletType] =
        w.copyWith(balance: w.balance + record.amount);
  }

  @override
  List<String> get knownPeople => List<String>.unmodifiable(_people);

  @override
  DateTime? get lastBackupAt => _lastBackupAt;

  @override
  Future<void> setLastBackupAt(DateTime? dt) async => _lastBackupAt = dt;

  @override
  WalletType get defaultWallet => _defaultWallet;

  @override
  Future<void> setDefaultWallet(WalletType wallet) async =>
      _defaultWallet = wallet;

  @override
  bool get autoBackupEnabled => _autoBackupEnabled;

  @override
  Future<void> setAutoBackupEnabled(bool enabled) async =>
      _autoBackupEnabled = enabled;

  @override
  String? get signedInEmail => _signedInEmail;

  @override
  Future<void> setSignedInEmail(String? email) async => _signedInEmail = email;

  @override
  bool get hasAnyLocalData =>
      _transactions.isNotEmpty || _funds.isNotEmpty || _collections.isNotEmpty;

  @override
  Map<String, dynamic> exportBackupPayload() => <String, dynamic>{};

  @override
  List<int> exportCompressedBackupBytes() =>
      gzip.encode(utf8.encode(jsonEncode(exportBackupPayload())));

  @override
  Future<void> importBackupBytes(List<int> bytes) async {}
}

void main() {
  late _InMemoryStorageService storage;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    storage = _InMemoryStorageService();
    await storage.addFunds(walletType: WalletType.cash, amount: 15000);
  });

  Widget createApp() {
    return ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(storage),
      ],
      child: const HesabatyApp(),
    );
  }

  testWidgets(
    'supports 4 scopes, partial loan collection, full settlement, and summary without CSV/PDF',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      // Verify all 4 tabs and initial balance
      expect(find.text('حساباتي'), findsOneWidget);
      expect(find.text('15,000 ج.م'), findsWidgets);
      expect(find.text('شخصي'), findsOneWidget);
      expect(find.text('لشخص آخر'), findsOneWidget);
      expect(find.text('صدقة'), findsOneWidget);
      expect(find.text('سلف'), findsOneWidget);

      // 1. Add a "لشخص آخر" expense (50) — should NOT create a loan record
      await tester.enterText(
        find.widgetWithText(TextField, 'المبلغ'),
        '50',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'البند / الصنف'),
        'هدية',
      );
      await tester.tap(find.text('لشخص آخر'));
      await tester.pumpAndSettle();

      final saveBtn = find.text('حفظ');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // 2. Add a "سلف" loan of 500 to "أحمد"
      await tester.tap(find.text('سلف'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'المبلغ'),
        '500',
      );
      final personField = find.widgetWithText(TextField, 'اسم الشخص *');
      await tester.ensureVisible(personField);
      await tester.enterText(personField, 'أحمد');

      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.text('14,450 ج.م'), findsWidgets);

      // 3. Switch to فلوس ليا tab: only أحمد is in active lending ledger (500 ج.م)
      await tester.tap(find.text('فلوس ليا'));
      await tester.pumpAndSettle();

      expect(find.text('فلوس ليا / سلف'), findsOneWidget);
      expect(find.text('أحمد'), findsOneWidget);
      expect(find.text('المتبقي: 500 ج.م'), findsOneWidget);

      // Partial collection: collect 200 into InstaPay
      await tester.tap(find.text('تحصيل').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'المبلغ المحصّل (ج.م)'),
        '200',
      );
      await tester.tap(find.text('إنستاباي / بنك'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل التحصيل'));
      await tester.pumpAndSettle();

      expect(find.text('المتبقي: 300 ج.م'), findsOneWidget);

      // Full remaining settlement using "تحصيل المبلغ بالكامل" chip
      await tester.tap(find.text('تحصيل').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('تحصيل المبلغ بالكامل'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل التحصيل'));
      await tester.pumpAndSettle();

      // Active remaining is 0 and أحمد moved to "تم السداد بالكامل (1)"
      expect(find.text('مفيش سلف متبقية حالياً'), findsOneWidget);
      expect(find.text('تم السداد بالكامل (1)'), findsOneWidget);

      // 4. Switch to ملخص الحساب tab: verify 4 cards and no CSV/PDF/Excel
      await tester.tap(find.text('ملخص الحساب'));
      await tester.pumpAndSettle();

      expect(find.text('إجمالي مصروفاتك الشخصية'), findsOneWidget);
      expect(find.text('السلف الممنوحة (فلوس ليا)'), findsOneWidget);
      expect(find.text('إجمالي الصدقات'), findsOneWidget);
      expect(find.text('المتبقي من الرصيد الأساسي'), findsOneWidget);

      expect(find.textContaining('PDF'), findsNothing);
      expect(find.textContaining('CSV'), findsNothing);
      expect(find.textContaining('Excel'), findsNothing);
    },
  );
}
