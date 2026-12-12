import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';
import '../widgets/settle_iou_sheet.dart';

/// Receivables / IOU screen (`فلوس ليا`) grouped by person with one-tap settlement.
class IouScreen extends ConsumerStatefulWidget {
  const IouScreen({super.key});

  @override
  ConsumerState<IouScreen> createState() => _IouScreenState();
}

class _IouScreenState extends ConsumerState<IouScreen> {
  bool _showSettledHistory = false;

  Future<void> _settleItem(TransactionModel tx) async {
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
          'تم استلام ${HesabatyFormatters.formatEgp(tx.amount)} وإضافتها إلى ${wallet.arabicName}',
        ),
      ),
    );
  }

  Future<void> _settlePerson(PersonIouGroup group) async {
    final wallet = await SettleIouSheet.show(
      context,
      title: 'كل مستحقات ${group.personName}',
      amount: group.totalOwed,
    );
    if (wallet == null || !mounted) return;
    final settled = await ref
        .read(hesabatyProvider.notifier)
        .settleAllForPerson(group.personName, wallet);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم تحصيل ${HesabatyFormatters.formatEgp(settled)} من ${group.personName} إلى ${wallet.arabicName}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hesabatyProvider);
    final groups = state.iousGroupedByPerson;
    final settled = state.settledIous;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          sliver: SliverList.list(
            children: [
              const Text(
                'فلوس ليا (المستحقات)',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'أي مبلغ دفعته لحد بيتسجل هنا لحد ما تستلمه ويرجع لمحفظتك.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),

              // Total Receivables Banner
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.sky.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.sky.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: AppColors.sky,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'إجمالي الفلوس اللي ليك بره',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            HesabatyFormatters.formatEgp(state.totalReceivables),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: AppColors.sky,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        '${groups.length} أشخاص',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Active vs Settled Toggle
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      selected: !_showSettledHistory,
                      label: Center(
                        child: Text(
                          'مستحقات نشطة (${state.unsettledIous.length})',
                        ),
                      ),
                      selectedColor: AppColors.sky,
                      backgroundColor: AppColors.surface,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: !_showSettledHistory
                            ? AppColors.background
                            : AppColors.textPrimary,
                      ),
                      side: BorderSide(
                        color: !_showSettledHistory
                            ? AppColors.sky
                            : AppColors.border,
                      ),
                      onSelected: (_) =>
                          setState(() => _showSettledHistory = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      selected: _showSettledHistory,
                      label: Center(
                        child: Text('تم استلامها (${settled.length})'),
                      ),
                      selectedColor: AppColors.emerald,
                      backgroundColor: AppColors.surface,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: _showSettledHistory
                            ? AppColors.background
                            : AppColors.textPrimary,
                      ),
                      side: BorderSide(
                        color: _showSettledHistory
                            ? AppColors.emerald
                            : AppColors.border,
                      ),
                      onSelected: (_) =>
                          setState(() => _showSettledHistory = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (!_showSettledHistory) ...[
                if (groups.isEmpty)
                  _EmptyIouState(
                    icon: Icons.verified_rounded,
                    title: 'مفيش فلوس متعلقة بره',
                    subtitle:
                        'كل اللي دفعته للغير تم تحصيله أو لسه مسجلتش مدفوعات لحد.',
                  )
                else
                  ...groups.map((group) {
                    return _PersonIouCard(
                      group: group,
                      onSettlePerson: () => _settlePerson(group),
                      onSettleItem: _settleItem,
                    );
                  }),
              ] else ...[
                if (settled.isEmpty)
                  _EmptyIouState(
                    icon: Icons.history_rounded,
                    title: 'لا يوجد سجل مدفوعات مستلمة بعد',
                    subtitle:
                        'لما تدوس "تم الاستلام" على أي مبلغ، هيظهر هنا بالتفصيل.',
                  )
                else
                  ...settled.map((tx) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.emerald.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.emerald,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tx.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${tx.personName ?? 'غير محدد'} • استُلم في ${tx.settledWalletType?.shortName ?? tx.walletType.shortName}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            HesabatyFormatters.formatEgp(tx.amount),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.emerald,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonIouCard extends StatelessWidget {
  const _PersonIouCard({
    required this.group,
    required this.onSettlePerson,
    required this.onSettleItem,
  });

  final PersonIouGroup group;
  final VoidCallback onSettlePerson;
  final ValueChanged<TransactionModel> onSettleItem;

  @override
  Widget build(BuildContext context) {
    final initial = group.personName.isNotEmpty
        ? group.personName.characters.first
        : '؟';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.sky.withValues(alpha: 0.16),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: AppColors.sky,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.personName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${group.items.length} بنود • الإجمالي ${HesabatyFormatters.formatEgp(group.totalOwed)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.sky,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (group.items.length > 1)
                FilledButton(
                  onPressed: onSettlePerson,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emerald,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'استلام الكل',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 8),
          ...group.items.map((item) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.walletType.shortName} • ${HesabatyFormatters.formatArabicDateTime(item.dateTime)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          HesabatyFormatters.formatEgp(item.amount),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.sky,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        OutlinedButton(
                          onPressed: () => onSettleItem(item),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.emerald,
                            side: BorderSide(
                              color: AppColors.emerald.withValues(alpha: 0.6),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'تم الاستلام',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _EmptyIouState extends StatelessWidget {
  const _EmptyIouState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.textMuted),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
