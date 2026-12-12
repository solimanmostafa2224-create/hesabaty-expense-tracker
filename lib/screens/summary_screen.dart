import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/transaction_model.dart';
import '../providers/hesabaty_providers.dart';
import '../widgets/transaction_tile.dart';

/// Daily & Monthly Breakdown Report (`ملخص الحساب`).
/// Strict constraint: zero CSV, Excel, or PDF export features.
class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  SummaryPeriod _period = SummaryPeriod.today;
  DateTimeRange? _customRange;

  (DateTime, DateTime) _resolveRange() {
    final now = DateTime.now();
    switch (_period) {
      case SummaryPeriod.today:
        return (
          DateTime(now.year, now.month, now.day),
          DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
        );
      case SummaryPeriod.thisWeek:
        // Egyptian week starts Saturday (weekday == 6).
        final daysSinceSaturday = (now.weekday % 7 + 1) % 7;
        final startDay = now.subtract(Duration(days: daysSinceSaturday));
        return (
          DateTime(startDay.year, startDay.month, startDay.day),
          DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
        );
      case SummaryPeriod.thisMonth:
        return (
          DateTime(now.year, now.month, 1),
          DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
        );
      case SummaryPeriod.custom:
        final range = _customRange ??
            DateTimeRange(
              start: DateTime(now.year, now.month, now.day),
              end: DateTime(now.year, now.month, now.day),
            );
        return (
          DateTime(range.start.year, range.start.month, range.start.day),
          DateTime(
            range.end.year,
            range.end.month,
            range.end.day,
            23,
            59,
            59,
            999,
          ),
        );
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final initial = _customRange ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day),
          end: DateTime(now.year, now.month, now.day),
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initial,
      locale: const Locale('ar', 'EG'),
      helpText: 'اختر الفترة',
      saveText: 'تأكيد',
      cancelText: 'إلغاء',
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _period = SummaryPeriod.custom;
      });
    }
  }

  String _rangeLabel(DateTime start, DateTime end) {
    if (_period == SummaryPeriod.today) return 'اليوم';
    if (_period == SummaryPeriod.thisWeek) return 'هذا الأسبوع';
    if (_period == SummaryPeriod.thisMonth) return 'هذا الشهر';
    if (start.year == end.year &&
        start.month == end.month &&
        start.day == end.day) {
      return HesabatyFormatters.formatArabicDay(start);
    }
    return '${HesabatyFormatters.formatArabicDay(start)} ← ${HesabatyFormatters.formatArabicDay(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hesabatyProvider);
    final (start, end) = _resolveRange();
    final summary = state.summaryForRange(start, end);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          sliver: SliverList.list(
            children: [
              const Text(
                'ملخص الحساب',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'الفترة: ${_rangeLabel(start, end)}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FilterChipItem(
                      label: 'اليوم',
                      selected: _period == SummaryPeriod.today,
                      onTap: () => setState(() => _period = SummaryPeriod.today),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipItem(
                      label: 'هذا الأسبوع',
                      selected: _period == SummaryPeriod.thisWeek,
                      onTap: () =>
                          setState(() => _period = SummaryPeriod.thisWeek),
                    ),
                    const SizedBox(width: 8),
                    _FilterChipItem(
                      label: 'هذا الشهر',
                      selected: _period == SummaryPeriod.thisMonth,
                      onTap: () =>
                          setState(() => _period = SummaryPeriod.thisMonth),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: Icon(
                        Icons.date_range_rounded,
                        size: 16,
                        color: _period == SummaryPeriod.custom
                            ? AppColors.background
                            : AppColors.emerald,
                      ),
                      label: Text(
                        _period == SummaryPeriod.custom
                            ? _rangeLabel(start, end)
                            : 'تاريخ مخصص',
                      ),
                      backgroundColor: _period == SummaryPeriod.custom
                          ? AppColors.emerald
                          : AppColors.surface,
                      side: BorderSide(
                        color: _period == SummaryPeriod.custom
                            ? AppColors.emerald
                            : AppColors.border,
                      ),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: _period == SummaryPeriod.custom
                            ? AppColors.background
                            : AppColors.textPrimary,
                      ),
                      onPressed: _pickCustomDateRange,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 4 Summary Cards (2x2)
              Row(
                children: [
                  Expanded(
                    child: _SummaryStatCard(
                      title: 'إجمالي مصروفاتك الشخصية',
                      amount: summary.personalTotal,
                      color: AppColors.rose,
                      icon: ExpenseType.personal.icon,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryStatCard(
                      title: 'مدفوعات للغير - مستردة',
                      amount: summary.othersTotal,
                      color: AppColors.sky,
                      icon: ExpenseType.others.icon,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _SummaryStatCard(
                      title: 'إجمالي الصدقات',
                      amount: summary.charityTotal,
                      color: AppColors.amber,
                      icon: ExpenseType.charity.icon,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryStatCard(
                      title: 'المتبقي من الرصيد الأساسي',
                      amount: summary.remainingBalance,
                      color: AppColors.emerald,
                      icon: Icons.account_balance_wallet_rounded,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Itemized list header
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'تفاصيل المشتريات والمعاملات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${summary.items.length} بند',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (summary.items.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 30,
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
                        Icons.event_note_rounded,
                        size: 38,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'لا توجد معاملات في هذه الفترة',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...summary.items.map((tx) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TransactionTile(
                      transaction: tx,
                      showDate: _period != SummaryPeriod.today,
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

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      selected: selected,
      showCheckmark: false,
      label: Text(label),
      selectedColor: AppColors.emerald,
      backgroundColor: AppColors.surface,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: selected ? AppColors.background : AppColors.textPrimary,
      ),
      side: BorderSide(
        color: selected ? AppColors.emerald : AppColors.border,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  const _SummaryStatCard({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
  });

  final String title;
  final double amount;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              HesabatyFormatters.formatEgp(amount),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
