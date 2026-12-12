import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabaty/models/transaction_model.dart';
import 'package:hesabaty/models/wallet_model.dart';
import 'package:hesabaty/providers/hesabaty_providers.dart';
import 'package:hesabaty/services/storage_service.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hesabaty_test_');
    storage = StorageService();
    await storage.init(testPath: tempDir.path);
  });

  tearDown(() async {
    await storage.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  HesabatyState buildState(StorageService s) {
    return HesabatyState(
      wallets: s.getAllWallets(),
      transactions: s.getAllTransactions(),
      funds: s.getAllFundRecords(),
      loanCollections: s.getAllLoanCollections(),
      knownPeople: s.knownPeople,
      defaultWallet: s.defaultWallet,
      autoBackupEnabled: s.autoBackupEnabled,
    );
  }

  test(
    'expense scopes: others counts in spending without creating debt; loan routes exclusively to lending ledger',
    () async {
      await storage.addFunds(walletType: WalletType.cash, amount: 5000);
      await storage.addFunds(walletType: WalletType.instapay, amount: 8000);
      await storage.addFunds(walletType: WalletType.vodafoneCash, amount: 2000);

      // 1. Personal spending (70)
      await storage.addTransaction(
        amount: 70,
        title: 'سوبر ماركت',
        walletType: WalletType.cash,
        expenseType: ExpenseType.personal,
      );

      // 2. Others / Misc spending (50) -> counts in personal spending, NO debt
      await storage.addTransaction(
        amount: 50,
        title: 'حاجة لحد',
        walletType: WalletType.cash,
        expenseType: ExpenseType.others,
      );

      // 3. Dedicated Loan (500 to Ahmed) -> excluded from personal spending, tracked in ledger
      await storage.addTransaction(
        amount: 500,
        title: 'سلفة لأحمد',
        walletType: WalletType.instapay,
        expenseType: ExpenseType.loan,
        personName: 'أحمد',
      );

      // 4. Charity (20)
      await storage.addTransaction(
        amount: 20,
        title: 'مساعدة',
        walletType: WalletType.cash,
        expenseType: ExpenseType.charity,
      );

      final state = buildState(storage);
      expect(state.walletFor(WalletType.cash).balance, 4860);
      expect(state.walletFor(WalletType.instapay).balance, 7500);
      expect(state.totalBalance, 14360);

      final summary = state.summaryForRange(DateTime(2020), DateTime(2030));
      expect(summary.purePersonalTotal, 70);
      expect(summary.othersTotal, 50);
      expect(summary.personalTotal, 120); // personal + others
      expect(summary.loansTotal, 500);
      expect(summary.charityTotal, 20);

      expect(state.activeLoanAccounts.length, 1);
      expect(state.activeLoanAccounts.first.personName, 'أحمد');
      expect(state.activeLoanAccounts.first.remainingBalance, 500);
      expect(state.totalReceivables, 500);
    },
  );

  test(
    'partial debt collection, full settlement, and reversible collection deletion',
    () async {
      await storage.addFunds(walletType: WalletType.cash, amount: 1000);

      // Lent 500 to أحمد from Cash (Cash -> 500)
      await storage.addTransaction(
        amount: 500,
        title: 'سلفة لأحمد',
        walletType: WalletType.cash,
        expenseType: ExpenseType.loan,
        personName: 'أحمد',
      );

      // Partial collection: 200 into Vodafone Cash
      final col1 = await storage.collectLoanPayment(
        personName: 'أحمد',
        amount: 200,
        receivingWallet: WalletType.vodafoneCash,
        note: 'دفعة أولى',
      );

      var state = buildState(storage);
      expect(state.walletFor(WalletType.vodafoneCash).balance, 200);
      expect(state.walletFor(WalletType.vodafoneCash).totalAdded, 0);
      expect(state.activeLoanAccounts.length, 1);
      expect(state.activeLoanAccounts.first.totalLent, 500);
      expect(state.activeLoanAccounts.first.totalCollected, 200);
      expect(state.activeLoanAccounts.first.remainingBalance, 300);
      expect(state.settledLoanAccounts, isEmpty);

      // Full remaining collection: 300 into InstaPay
      await storage.collectLoanPayment(
        personName: 'أحمد',
        amount: 300,
        receivingWallet: WalletType.instapay,
        note: 'الباقي',
      );

      state = buildState(storage);
      expect(state.walletFor(WalletType.instapay).balance, 300);
      expect(state.walletFor(WalletType.instapay).totalAdded, 0);
      expect(state.activeLoanAccounts, isEmpty);
      expect(state.settledLoanAccounts.length, 1);
      expect(state.settledLoanAccounts.first.remainingBalance, 0);
      expect(state.settledLoanAccounts.first.isFullySettled, isTrue);
      expect(state.settledLoanAccounts.first.history.length, 3);
      expect(state.totalReceivables, 0);

      // Deleting the first collection reverses wallet credit and restores 200 debt
      await storage.deleteLoanCollection(col1.id);
      state = buildState(storage);
      expect(state.walletFor(WalletType.vodafoneCash).balance, 0);
      expect(state.activeLoanAccounts.length, 1);
      expect(state.activeLoanAccounts.first.remainingBalance, 200);
    },
  );

  test(
    'v1.1.0 compressed backup round-trip and v1.0.0 backward-compatible restore',
    () async {
      await storage.addFunds(
        walletType: WalletType.cash,
        amount: 3000,
        note: 'رصيد بداية',
      );
      await storage.addTransaction(
        amount: 500,
        title: 'سلفة لعمرو',
        walletType: WalletType.cash,
        expenseType: ExpenseType.loan,
        personName: 'عمرو',
      );
      await storage.collectLoanPayment(
        personName: 'عمرو',
        amount: 200,
        receivingWallet: WalletType.instapay,
        note: 'قسط',
      );

      final compressedBytes = storage.exportCompressedBackupBytes();
      expect(compressedBytes[0], 0x1F);
      expect(compressedBytes[1], 0x8B);

      final restoreDir = await Directory.systemTemp.createTemp('hesabaty_rest_');
      await storage.close();
      final restored = StorageService();
      try {
        await restored.init(testPath: restoreDir.path);
        await restored.importBackupBytes(compressedBytes);

        final state = buildState(restored);
        expect(state.walletFor(WalletType.cash).balance, 2500);
        expect(state.walletFor(WalletType.instapay).balance, 200);
        expect(state.activeLoanAccounts.length, 1);
        expect(state.activeLoanAccounts.first.remainingBalance, 300);

        // Verify v1.0.0 JSON backup (without loanCollections key) restores cleanly
        final v1Payload = jsonEncode(<String, dynamic>{
          'schemaVersion': 1,
          'wallets': [
            {
              'type': 'cash',
              'balance': 1000.0,
              'totalAdded': 1000.0,
              'updatedAt': DateTime.now().toIso8601String(),
            }
          ],
          'transactions': [
            {
              'id': 'legacy_1',
              'amount': 100.0,
              'title': 'طلبات',
              'walletType': 'cash',
              'dateTime': DateTime.now().toIso8601String(),
              'expenseType': 'others',
              'personName': 'خالد',
              'isSettled': false,
            }
          ],
          'funds': [],
          'knownPeople': ['خالد'],
        });
        await restored.importBackupBytes(utf8.encode(v1Payload));
        final legacyState = buildState(restored);
        expect(legacyState.walletFor(WalletType.cash).balance, 1000);
        expect(legacyState.transactions.length, 1);
        expect(legacyState.loanCollections, isEmpty);
        expect(legacyState.activeLoanAccounts, isEmpty);
      } finally {
        await restored.close();
        if (await restoreDir.exists()) {
          await restoreDir.delete(recursive: true);
        }
      }
    },
  );
}
