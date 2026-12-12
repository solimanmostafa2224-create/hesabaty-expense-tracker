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

  test('multi-wallet top-ups, personal deductions, IOUs, and charity tracking',
      () async {
    await storage.addFunds(walletType: WalletType.cash, amount: 5000);
    await storage.addFunds(walletType: WalletType.instapay, amount: 8000);
    await storage.addFunds(walletType: WalletType.vodafoneCash, amount: 2000);

    final walletsBefore = storage.getAllWallets();
    final totalBefore =
        walletsBefore.fold<double>(0.0, (sum, w) => sum + w.balance);
    expect(totalBefore, 15000);

    // 1. Personal expense from Cash
    await storage.addTransaction(
      amount: 70,
      title: 'سوبر ماركت',
      walletType: WalletType.cash,
      expenseType: ExpenseType.personal,
    );

    // 2. Paid for Ahmed (IOU) from InstaPay
    final ahmedTx = await storage.addTransaction(
      amount: 50,
      title: 'طلبات لأحمد',
      walletType: WalletType.instapay,
      expenseType: ExpenseType.others,
      personName: 'أحمد',
    );

    // 3. Charity from Cash
    await storage.addTransaction(
      amount: 20,
      title: 'مساعدة',
      walletType: WalletType.cash,
      expenseType: ExpenseType.charity,
    );

    final state = HesabatyState(
      wallets: storage.getAllWallets(),
      transactions: storage.getAllTransactions(),
      funds: storage.getAllFundRecords(),
      knownPeople: storage.knownPeople,
      defaultWallet: storage.defaultWallet,
      autoBackupEnabled: storage.autoBackupEnabled,
    );

    expect(state.walletFor(WalletType.cash).balance, 4910);
    expect(state.walletFor(WalletType.instapay).balance, 7950);
    expect(state.totalBalance, 14860);

    final summary = state.summaryForRange(
      DateTime(2020),
      DateTime(2030),
    );
    expect(summary.personalTotal, 70);
    expect(summary.othersTotal, 50);
    expect(summary.charityTotal, 20);
    expect(summary.remainingBalance, 14860);

    // Settle Ahmed's IOU into Vodafone Cash (should NOT increase totalAdded)
    expect(state.unsettledIous.length, 1);
    await storage.settleIou(ahmedTx.id, WalletType.vodafoneCash);

    final afterSettleWallets = storage.getAllWallets();
    final vfWallet = afterSettleWallets
        .firstWhere((w) => w.type == WalletType.vodafoneCash);
    expect(vfWallet.balance, 2050);
    expect(vfWallet.totalAdded, 2000); // Not counted as new income!

    final txsAfter = storage.getAllTransactions();
    final settledTx = txsAfter.firstWhere((t) => t.id == ahmedTx.id);
    expect(settledTx.isSettled, isTrue);
    expect(settledTx.settledWalletType, WalletType.vodafoneCash);
  });

  test('settleAllForPerson settles multiple items and reverses on delete',
      () async {
    await storage.addFunds(walletType: WalletType.cash, amount: 1000);

    await storage.addTransaction(
      amount: 100,
      title: 'غداء',
      walletType: WalletType.cash,
      expenseType: ExpenseType.others,
      personName: 'كريم',
    );
    await storage.addTransaction(
      amount: 150,
      title: 'توصيلة',
      walletType: WalletType.cash,
      expenseType: ExpenseType.others,
      personName: 'كريم',
    );

    final settledTotal =
        await storage.settleAllForPerson('كريم', WalletType.instapay);
    expect(settledTotal, 250);

    final cashAfter = storage
        .getAllWallets()
        .firstWhere((w) => w.type == WalletType.cash);
    final instaAfter = storage
        .getAllWallets()
        .firstWhere((w) => w.type == WalletType.instapay);
    expect(cashAfter.balance, 750);
    expect(instaAfter.balance, 250);
    expect(instaAfter.totalAdded, 0);

    // Deleting a settled transaction reverses both source deduction & settlement credit
    final firstTx = storage.getAllTransactions().first;
    await storage.deleteTransaction(firstTx.id);
    final cashReverted = storage
        .getAllWallets()
        .firstWhere((w) => w.type == WalletType.cash);
    final instaReverted = storage
        .getAllWallets()
        .firstWhere((w) => w.type == WalletType.instapay);
    expect(cashReverted.balance, 750 + firstTx.amount);
    expect(instaReverted.balance, 250 - firstTx.amount);
  });

  test('compressed JSON backup export and restore round-trips all boxes',
      () async {
    await storage.addFunds(
      walletType: WalletType.cash,
      amount: 3000,
      note: 'رصيد بداية',
    );
    await storage.addTransaction(
      amount: 120,
      title: 'بنزين',
      walletType: WalletType.cash,
      expenseType: ExpenseType.personal,
    );
    await storage.addTransaction(
      amount: 80,
      title: 'مواصلات لعمرو',
      walletType: WalletType.cash,
      expenseType: ExpenseType.others,
      personName: 'عمرو',
    );

    final compressedBytes = storage.exportCompressedBackupBytes();
    expect(compressedBytes.length, greaterThan(10));
    expect(compressedBytes[0], 0x1F);
    expect(compressedBytes[1], 0x8B);

    // Restore into a completely separate Hive box directory
    final restoreDir = await Directory.systemTemp.createTemp('hesabaty_rest_');
    await storage.close();
    final restoredStorage = StorageService();
    try {
      await restoredStorage.init(testPath: restoreDir.path);
      await restoredStorage.importBackupBytes(compressedBytes);

      final wallets = restoredStorage.getAllWallets();
      final cash = wallets.firstWhere((w) => w.type == WalletType.cash);
      expect(cash.balance, 2800);
      expect(cash.totalAdded, 3000);
      expect(restoredStorage.getAllTransactions().length, 2);
      expect(restoredStorage.getAllFundRecords().length, 1);
      expect(restoredStorage.knownPeople, contains('عمرو'));
    } finally {
      await restoredStorage.close();
      if (await restoreDir.exists()) {
        await restoreDir.delete(recursive: true);
      }
    }
  });
}
