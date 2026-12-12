import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';
import '../widgets/collect_payment_sheet.dart';

/// People-centric Receivables & Partial Collection Ledger (`فلوس ليا / سلف`).
class IouScreen extends ConsumerStatefulWidget {
  const IouScreen({super.key});

  @override
  ConsumerState<IouScreen> createState() => _IouScreenState();
}

class _IouScreenState extends ConsumerState<IouScreen> {
  bool _settledSectionExpanded = false;

  Future<void> _openCollectSheet(PersonLoanAccount account) async {
    await CollectPaymentSheet.show(
      context,
      personName: account.personName,
      remainingBalance: account.remainingBalance,
    );
  }

  Future<void> _handleDeleteCollection(PersonLedgerEntry entry) async {
    final record = entry.collectionRecord;
    if (record == null) return;

    final notifier = ref.read(hesabatyProvider.notifier);
    final removed = await notifier.deleteLoanCollection(record.id);
    if (removed == null || !mounted) return;

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم حذف تحصيل ${HesabatyFormatters.formatEgp(removed.amount)} من ${removed.personName}',
        ),
        action: SnackBarAction(
          label: 'تراجع',
          textColor: AppColors.emerald,
          onPressed: () => notifier.restoreLoanCollection(removed),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hesabatyProvider);
    final activeAccounts = state.activeLoanAccounts;
    final settledAccounts = state.settledLoanAccounts;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          sliver: SliverList.list(
            children: [
              const Text(
                'فلوس ليا / سلف',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'متابعة السلف والتحصيل الجزئي أو الكلي لكل شخص مع سجل كامل بالدفعات.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),

              // High-contrast Total Receivables Banner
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
                        Icons.handshake_rounded,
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
                            'إجمالي المتبقي ليك بره',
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
                        '${activeAccounts.length} أشخاص',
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
              const SizedBox(height: 16),

              if (activeAccounts.isEmpty)
                const _EmptyLedgerState(
                  icon: Icons.verified_rounded,
                  title: 'مفيش سلف متبقية حالياً',
                  subtitle:
                      'أي مبلغ تسجله كـ "سلف" هيظهر هنا باسم الشخص عشان تتابع تحصيله بسهولة.',
                )
              else
                ...activeAccounts.map(
                  (account) => _PersonLoanAccountCard(
                    account: account,
                    onCollect: () => _openCollectSheet(account),
                    onDeleteCollection: _handleDeleteCollection,
                  ),
                ),

              // Collapsible "تم السداد بالكامل" (Settled) Section
              if (settledAccounts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: AppColors.border),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      initiallyExpanded: _settledSectionExpanded,
                      onExpansionChanged: (expanded) =>
                          setState(() => _settledSectionExpanded = expanded),
                      leading: Container(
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
                      title: Text(
                        'تم السداد بالكامل (${settledAccounts.length})',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppColors.emerald,
                        ),
                      ),
                      subtitle: const Text(
                        'أشخاص سددوا كامل المبالغ المستحقة عليهم',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      childrenPadding:
                          const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      children: settledAccounts
                          .map(
                            (account) => _PersonLoanAccountCard(
                              account: account,
                              onCollect: null,
                              onDeleteCollection: _handleDeleteCollection,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonLoanAccountCard extends StatelessWidget {
  const _PersonLoanAccountCard({
    required this.account,
    required this.onCollect,
    required this.onDeleteCollection,
  });

  final PersonLoanAccount account;
  final VoidCallback? onCollect;
  final ValueChanged<PersonLedgerEntry> onDeleteCollection;

  @override
  Widget build(BuildContext context) {
    final initial = account.personName.isNotEmpty
        ? account.personName.characters.first
        : '؟';
    final isSettled = account.isFullySettled;
    final accent = isSettled ? AppColors.emerald : AppColors.sky;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isSettled ? AppColors.background : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSettled
              ? AppColors.emerald.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: accent.withValues(alpha: 0.16),
                      child: Text(
                        initial,
                        style: TextStyle(
                          color: accent,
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
                            account.personName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isSettled
                                ? 'مسدد بالكامل • ${HesabatyFormatters.formatEgp(account.totalLent)}'
                                : 'المتبقي: ${HesabatyFormatters.formatEgp(account.remainingBalance)}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!isSettled && onCollect != null)
                      FilledButton.icon(
                        onPressed: onCollect,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.emerald,
                          foregroundColor: AppColors.background,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          minimumSize: Size.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.payments_rounded, size: 17),
                        label: const Text(
                          'تحصيل',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: account.progressRatio,
                    minHeight: 6,
                    backgroundColor: AppColors.background,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isSettled ? AppColors.emerald : AppColors.sky,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'إجمالي السلف: ${HesabatyFormatters.formatEgp(account.totalLent)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      'المحصّل: ${HesabatyFormatters.formatEgp(account.totalCollected)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.emerald,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Expandable per-person history of loans & collections
          Material(
            type: MaterialType.transparency,
            child: Theme(
              data: Theme.of(context).copyWith(
                dividerColor: AppColors.border,
              ),
              child: ExpansionTile(
                dense: true,
                tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                title: Text(
                  'سجل السلف والتحصيلات (${account.history.length})',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                children: account.history.map((entry) {
                  final isCollection = entry.kind == LedgerEntryKind.collection;
                  final entryColor =
                      isCollection ? AppColors.emerald : AppColors.sky;

                  return Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSettled
                          ? AppColors.surface
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: entryColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isCollection
                              ? Icons.south_west_rounded
                              : Icons.north_east_rounded,
                          color: entryColor,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isCollection
                                    ? (entry.note != null &&
                                            entry.note!.isNotEmpty
                                        ? 'تحصيل • ${entry.note!}'
                                        : 'تحصيل دفعة')
                                    : entry.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${entry.walletType.shortName} • ${HesabatyFormatters.formatArabicDateTime(entry.dateTime)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isCollection
                              ? '+${HesabatyFormatters.formatEgp(entry.amount)}'
                              : HesabatyFormatters.formatEgp(entry.amount),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: entryColor,
                          ),
                        ),
                        if (isCollection && entry.collectionRecord != null) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: 'حذف التحصيل',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            onPressed: () => onDeleteCollection(entry),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLedgerState extends StatelessWidget {
  const _EmptyLedgerState({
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
