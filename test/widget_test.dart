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
    final tx = TransactionModel(
      id: id ?? 'tx_${++_seq}',
      amount: amount,
      title: title.trim(),
      walletType: walletType,
      dateTime: dateTime ?? DateTime.now(),
      expenseType: expenseType,
      personName: expenseType == ExpenseType.others ? personName?.trim() : null,
    );
    _transactions[tx.id] = tx;
    final w = _wallets[walletType]!;
    _wallets[walletType] = w.copyWith(balance: w.balance - amount);
    if (tx.personName != null && tx.personName!.isNotEmpty) {
      _people.remove(tx.personName);
      _people.insert(0, tx.personName!);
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
    _wallets[removed.walletType] = w.copyWith(balance: w.balance + removed.amount);
    return removed;
  }

  @override
  Future<void> restoreTransaction(TransactionModel tx) async {
    _transactions[tx.id] = tx;
    final w = _wallets[tx.walletType]!;
    _wallets[tx.walletType] = w.copyWith(balance: w.balance - tx.amount);
  }

  @override
  Future<void> settleIou(
    String transactionId,
    WalletType receivingWallet,
  ) async {
    final tx = _transactions[transactionId];
    if (tx == null || tx.isSettled) return;
    _transactions[transactionId] = tx.copyWith(
      isSettled: true,
      settledAt: DateTime.now(),
      settledWalletType: receivingWallet,
    );
    final w = _wallets[receivingWallet]!;
    _wallets[receivingWallet] = w.copyWith(balance: w.balance + tx.amount);
  }

  @override
  Future<double> settleAllForPerson(
    String personKey,
    WalletType receivingWallet,
  ) async {
    var total = 0.0;
    for (final tx in _transactions.values.toList()) {
      if (tx.expenseType == ExpenseType.others &&
          !tx.isSettled &&
          (tx.personName ?? '') == personKey) {
        await settleIou(tx.id, receivingWallet);
        total += tx.amount;
      }
    }
    return total;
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
  bool get hasAnyLocalData => _transactions.isNotEmpty || _funds.isNotEmpty;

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
    'renders RTL Arabic navigation, quick-add expense, IOU settlement, and summary without CSV/PDF',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      // Verify RTL and 4 tabs
      expect(find.text('حساباتي'), findsOneWidget);
      expect(find.text('15,000 ج.م'), findsWidgets);
      expect(find.text('الرئيسية'), findsOneWidget);
      expect(find.text('فلوس ليا'), findsOneWidget);
      expect(find.text('ملخص الحساب'), findsOneWidget);
      expect(find.text('الإعدادات والنسخ'), findsOneWidget);

      // Quick-add an IOU expense for "أحمد"
      await tester.enterText(
        find.widgetWithText(TextField, 'المبلغ'),
        '100',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'البند / الصنف'),
        'طلبات البيت',
      );
      await tester.tap(find.text('لشخص آخر'));
      await tester.pumpAndSettle();

      final personField = find.widgetWithText(TextField, 'اسم الشخص (اختياري)');
      await tester.ensureVisible(personField);
      await tester.enterText(personField, 'أحمد');

      final saveBtn = find.text('حفظ');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 600),
      );
      await tester.pumpAndSettle();
      expect(find.text('14,900 ج.م'), findsWidgets);

      // Switch to فلوس ليا tab and settle أحمد's IOU into InstaPay
      await tester.tap(find.text('فلوس ليا'));
      await tester.pumpAndSettle();

      expect(find.text('أحمد'), findsOneWidget);
      expect(find.text('تم الاستلام'), findsOneWidget);

      await tester.tap(find.text('تم الاستلام'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('إنستاباي / بنك'));
      await tester.pumpAndSettle();

      // Back to 15,000 EGP total and 0 active receivables
      expect(find.text('0 ج.م'), findsWidgets);

      // Switch to ملخص الحساب tab and verify all 4 cards & absence of CSV/PDF/Excel
      await tester.tap(find.text('ملخص الحساب'));
      await tester.pumpAndSettle();

      expect(find.text('إجمالي مصروفاتك الشخصية'), findsOneWidget);
      expect(find.text('مدفوعات للغير - مستردة'), findsOneWidget);
      expect(find.text('إجمالي الصدقات'), findsOneWidget);
      expect(find.text('المتبقي من الرصيد الأساسي'), findsOneWidget);

      expect(find.textContaining('PDF'), findsNothing);
      expect(find.textContaining('CSV'), findsNothing);
      expect(find.textContaining('Excel'), findsNothing);

      // Switch to الإعدادات والنسخ tab
      await tester.tap(find.text('الإعدادات والنسخ'));
      await tester.pumpAndSettle();

      expect(find.text('تسجيل الدخول بحساب جوجل (One-Tap)'), findsOneWidget);
    },
  );
}
