import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';
import '../widgets/add_funds_sheet.dart';
import '../widgets/settle_iou_sheet.dart';
import '../widgets/transaction_tile.dart';
import '../widgets/voice_expense_sheet.dart';

/// Home tab: total balance, 3 Egyptian wallets, <3s quick-add bar, and recent items.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _amountController = TextEditingController();
  final _titleController = TextEditingController();
  final _personController = TextEditingController();
  final _amountFocus = FocusNode();

  WalletType? _selectedWallet;
  ExpenseType _selectedExpenseType = ExpenseType.personal;

  @override
  void dispose() {
    _amountController.dispose();
    _titleController.dispose();
    _personController.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _submitQuickAdd(WalletType fallbackWallet) async {
    final normalizedAmt = _amountController.text.trim().replaceAll(',', '');
    final amount = double.tryParse(normalizedAmt);
    final title = _titleController.text.trim();

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب مبلغ صحيح أكبر من صفر')),
      );
      _amountFocus.requestFocus();
      return;
    }

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسم المصروف (مثال: سوبر ماركت)')),
      );
      return;
    }

    final wallet = _selectedWallet ?? fallbackWallet;
    final personName = _selectedExpenseType == ExpenseType.others
        ? _personController.text.trim()
        : null;

    await ref.read(hesabatyProvider.notifier).addTransaction(
          amount: amount,
          title: title,
          walletType: wallet,
          expenseType: _selectedExpenseType,
          personName: personName,
        );

    _amountController.clear();
    _titleController.clear();
    _personController.clear();
    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم خصم ${HesabatyFormatters.formatEgp(amount)} (${_selectedExpenseType.shortName})',
          ),
        ),
      );
    }
  }

  Future<void> _handleDelete(TransactionModel tx) async {
    final notifier = ref.read(hesabatyProvider.notifier);
    final removed = await notifier.deleteTransaction(tx.id);
    if (removed == null || !mounted) return;

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم حذف "${removed.title}"'),
        action: SnackBarAction(
          label: 'تراجع',
          textColor: AppColors.emerald,
          onPressed: () => notifier.restoreTransaction(removed),
        ),
      ),
    );
  }

  Future<void> _handleSettle(TransactionModel tx) async {
    final wallet = await SettleIouSheet.show(
      context,
      title: tx.title,
      amount: tx.amount,
    );
    if (wallet == null || !mounted) return;
    await ref.read(hesabatyProvider.notifier).settleIou(tx.id, wallet);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم استلام ${HesabatyFormatters.formatEgp(tx.amount)} في ${wallet.arabicName}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hesabatyProvider);
    final activeWallet = _selectedWallet ?? state.defaultWallet;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    final todaySummary = state.summaryForRange(todayStart, todayEnd);
    final recent = state.transactions.take(15).toList(growable: false);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          sliver: SliverList.list(
            children: [
              // Header row
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'حساباتي',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'إدارة مصاريفك ومحافظك في ثواني',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: () => VoiceExpenseSheet.show(context),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.emerald,
                      side: const BorderSide(color: AppColors.border),
                    ),
                    tooltip: 'إدخال صوتي',
                    icon: const Icon(Icons.graphic_eq_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Total Balance Hero Card
              _TotalBalanceCard(
                totalBalance: state.totalBalance,
                lastBackupAt: state.lastBackupAt,
                onAddFunds: () => AddFundsSheet.show(context),
              ),
              const SizedBox(height: 12),

              // 3 Egyptian Wallets Row
              Row(
                children: state.wallets.map((wallet) {
                  final index = state.wallets.indexOf(wallet);
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        end: index < state.wallets.length - 1 ? 8 : 0,
                      ),
                      child: _WalletCard(
                        wallet: wallet,
                        onTap: () => AddFundsSheet.show(
                          context,
                          initialWallet: wallet.type,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Speed-first Quick Add Card (< 3 seconds)
              _QuickAddCard(
                amountController: _amountController,
                titleController: _titleController,
                personController: _personController,
                amountFocus: _amountFocus,
                selectedWallet: activeWallet,
                selectedExpenseType: _selectedExpenseType,
                knownPeople: state.knownPeople,
                onWalletChanged: (w) => setState(() => _selectedWallet = w),
                onExpenseTypeChanged: (t) =>
                    setState(() => _selectedExpenseType = t),
                onSubmit: () => _submitQuickAdd(activeWallet),
              ),
              const SizedBox(height: 14),

              // Today's mini strip
              Row(
                children: [
                  Expanded(
                    child: _TodayMiniPill(
                      label: 'مصروفك اليوم',
                      amount: todaySummary.personalTotal,
                      color: AppColors.rose,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TodayMiniPill(
                      label: 'فلوس ليا (معلقة)',
                      amount: state.totalReceivables,
                      color: AppColors.sky,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _TodayMiniPill(
                      label: 'الصدقات اليوم',
                      amount: todaySummary.charityTotal,
                      color: AppColors.amber,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Recent transactions header
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'أحدث المعاملات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'اسحب لليسار للحذف',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (recent.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 28,
                    horizontal: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.receipt_long_rounded,
                        size: 38,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'مفيش مصاريف متسجلة لسه',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'ضيف رصيدك الأول وسجل أي مصروف في ثواني بالكتابة أو بالميكروفون.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...recent.map((tx) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TransactionTile(
                      transaction: tx,
                      onDelete: () => _handleDelete(tx),
                      onSettle: (tx.expenseType == ExpenseType.others &&
                              !tx.isSettled)
                          ? () => _handleSettle(tx)
                          : null,
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _TotalBalanceCard extends StatelessWidget {
  const _TotalBalanceCard({
    required this.totalBalance,
    required this.lastBackupAt,
    required this.onAddFunds,
  });

  final double totalBalance;
  final DateTime? lastBackupAt;
  final VoidCallback onAddFunds;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.surface, Color(0xFF162235)],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'إجمالي الرصيد المتاح',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onAddFunds,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.emerald,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'إضافة رصيد',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            HesabatyFormatters.formatEgp(totalBalance),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w900,
              color: totalBalance < 0 ? AppColors.rose : AppColors.emerald,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.cloud_done_outlined,
                size: 14,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  HesabatyFormatters.formatBackupStatus(lastBackupAt),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.wallet,
    required this.onTap,
  });

  final WalletModel wallet;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = wallet.type.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(wallet.type.icon, color: color, size: 16),
                ),
                const Spacer(),
                Icon(
                  Icons.add_circle_outline_rounded,
                  size: 15,
                  color: color.withValues(alpha: 0.8),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              wallet.type.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                HesabatyFormatters.formatEgp(wallet.balance),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: wallet.balance < 0
                      ? AppColors.rose
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddCard extends StatelessWidget {
  const _QuickAddCard({
    required this.amountController,
    required this.titleController,
    required this.personController,
    required this.amountFocus,
    required this.selectedWallet,
    required this.selectedExpenseType,
    required this.knownPeople,
    required this.onWalletChanged,
    required this.onExpenseTypeChanged,
    required this.onSubmit,
  });

  final TextEditingController amountController;
  final TextEditingController titleController;
  final TextEditingController personController;
  final FocusNode amountFocus;
  final WalletType selectedWallet;
  final ExpenseType selectedExpenseType;
  final List<String> knownPeople;
  final ValueChanged<WalletType> onWalletChanged;
  final ValueChanged<ExpenseType> onExpenseTypeChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_rounded, color: AppColors.emerald, size: 18),
              SizedBox(width: 6),
              Text(
                'إضافة سريعة للمصروف',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: amountController,
                  focusNode: amountFocus,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppColors.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'المبلغ',
                    hintText: '70',
                    suffixText: 'ج.م',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: titleController,
                  textInputAction:
                      selectedExpenseType == ExpenseType.others
                          ? TextInputAction.next
                          : TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'البند / الصنف',
                    hintText: 'سوبر ماركت',
                    isDense: true,
                  ),
                  onSubmitted: (_) {
                    if (selectedExpenseType != ExpenseType.others) {
                      onSubmit();
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Category chips
          Row(
            children: ExpenseType.values.map((type) {
              final selected = type == selectedExpenseType;
              return Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: type != ExpenseType.values.last ? 6 : 0,
                  ),
                  child: ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    label: Center(
                      child: Text(
                        type.shortName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    selectedColor: type.color,
                    backgroundColor: AppColors.background,
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.background
                          : AppColors.textPrimary,
                    ),
                    side: BorderSide(
                      color: selected ? type.color : AppColors.border,
                    ),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => onExpenseTypeChanged(type),
                  ),
                ),
              );
            }).toList(),
          ),
          if (selectedExpenseType == ExpenseType.others) ...[
            const SizedBox(height: 10),
            TextField(
              controller: personController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'اسم الشخص (اختياري)',
                hintText: 'مثال: أحمد',
                isDense: true,
                prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
              ),
              onSubmitted: (_) => onSubmit(),
            ),
            if (knownPeople.isNotEmpty) ...[
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: knownPeople.take(6).map((person) {
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ActionChip(
                        backgroundColor: AppColors.background,
                        side: const BorderSide(color: AppColors.border),
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          person,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.sky,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () {
                          personController.text = person;
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
          const SizedBox(height: 8),
          // Wallet chips + Save CTA
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: WalletType.values.map((wallet) {
                    final selected = wallet == selectedWallet;
                    return ChoiceChip(
                      selected: selected,
                      showCheckmark: false,
                      label: Text(wallet.shortName),
                      selectedColor: wallet.color.withValues(alpha: 0.22),
                      backgroundColor: AppColors.background,
                      labelStyle: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color:
                            selected ? wallet.color : AppColors.textSecondary,
                      ),
                      side: BorderSide(
                        color: selected ? wallet.color : AppColors.border,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => onWalletChanged(wallet),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onSubmit,
                style: FilledButton.styleFrom(
                  backgroundColor: selectedExpenseType.color,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'حفظ',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TodayMiniPill extends StatelessWidget {
  const _TodayMiniPill({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              HesabatyFormatters.formatEgp(amount),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
