import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';

/// Fast, `const`-friendly transaction list tile with category & wallet badges.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    this.onDelete,
    this.onSettle,
    this.showDate = true,
  });

  final TransactionModel transaction;
  final VoidCallback? onDelete;
  final VoidCallback? onSettle;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final categoryColor = transaction.expenseType.color;
    final walletColor = transaction.walletType.color;
    final subtitleTime = showDate
        ? HesabatyFormatters.formatArabicDateTime(transaction.dateTime)
        : HesabatyFormatters.formatTime12h(transaction.dateTime);

    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: categoryColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              transaction.expenseType.icon,
              color: categoryColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _MiniBadge(
                      label: transaction.expenseType.shortName,
                      color: categoryColor,
                    ),
                    _MiniBadge(
                      label: transaction.walletType.shortName,
                      color: walletColor,
                    ),
                    if (transaction.expenseType == ExpenseType.others &&
                        transaction.personName != null &&
                        transaction.personName!.isNotEmpty)
                      _MiniBadge(
                        label: transaction.isSettled
                            ? '${transaction.personName!} ✓'
                            : transaction.personName!,
                        color: transaction.isSettled
                            ? AppColors.emerald
                            : AppColors.sky,
                      ),
                    Text(
                      subtitleTime,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                HesabatyFormatters.formatEgp(transaction.amount),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: categoryColor,
                ),
              ),
              if (onSettle != null &&
                  transaction.expenseType == ExpenseType.others &&
                  !transaction.isSettled) ...[
                const SizedBox(height: 4),
                InkWell(
                  onTap: onSettle,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.emerald.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'تم الاستلام',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.emerald,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );

    if (onDelete == null) return tile;

    return Dismissible(
      key: ValueKey<String>(transaction.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete!(),
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 20),
        decoration: BoxDecoration(
          color: AppColors.rose.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.rose.withValues(alpha: 0.5)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'حذف',
              style: TextStyle(
                color: AppColors.rose,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(width: 6),
            Icon(Icons.delete_outline_rounded, color: AppColors.rose),
          ],
        ),
      ),
      child: tile,
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
