import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';

/// Flexible partial or full debt collection modal sheet (`تحصيل`).
class CollectPaymentSheet extends ConsumerStatefulWidget {
  const CollectPaymentSheet({
    super.key,
    required this.personName,
    required this.remainingBalance,
  });

  final String personName;
  final double remainingBalance;

  static Future<bool?> show(
    BuildContext context, {
    required String personName,
    required double remainingBalance,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CollectPaymentSheet(
        personName: personName,
        remainingBalance: remainingBalance,
      ),
    );
  }

  @override
  ConsumerState<CollectPaymentSheet> createState() =>
      _CollectPaymentSheetState();
}

class _CollectPaymentSheetState extends ConsumerState<CollectPaymentSheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late WalletType _receivingWallet;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _receivingWallet = ref.read(hesabatyProvider).defaultWallet;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _fillAmount(double amount) {
    final formatted = HesabatyFormatters.formatNumber(amount).replaceAll(',', '');
    setState(() {
      _amountController.text = formatted;
      _errorText = null;
    });
  }

  Future<void> _submit() async {
    final normalized = _amountController.text.trim().replaceAll(',', '');
    final amount = double.tryParse(normalized);

    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'اكتب مبلغ التحصيل بشكل صحيح');
      return;
    }

    if (amount > widget.remainingBalance + 0.005) {
      setState(
        () => _errorText =
            'المبلغ أكبر من المتبقي (${HesabatyFormatters.formatEgp(widget.remainingBalance)})',
      );
      return;
    }

    final clampedAmount =
        amount > widget.remainingBalance ? widget.remainingBalance : amount;

    await ref.read(hesabatyProvider.notifier).collectLoanPayment(
          personName: widget.personName,
          amount: clampedAmount,
          receivingWallet: _receivingWallet,
          note: _noteController.text,
        );

    if (!mounted) return;
    Navigator.of(context).pop(true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تم تحصيل ${HesabatyFormatters.formatEgp(clampedAmount)} من ${widget.personName} إلى ${_receivingWallet.arabicName}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final halfAmount = (widget.remainingBalance / 2);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.payments_rounded,
                    color: AppColors.emerald,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'تحصيل من ${widget.personName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'المتبقي عليه: ${HesabatyFormatters.formatEgp(widget.remainingBalance)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.sky,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.emerald,
              ),
              decoration: InputDecoration(
                labelText: 'المبلغ المحصّل (ج.م)',
                hintText: 'مثال: 200',
                suffixText: 'ج.م',
                errorText: _errorText,
              ),
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  backgroundColor: AppColors.emerald.withValues(alpha: 0.16),
                  side: BorderSide(
                    color: AppColors.emerald.withValues(alpha: 0.5),
                  ),
                  avatar: const Icon(
                    Icons.done_all_rounded,
                    size: 16,
                    color: AppColors.emerald,
                  ),
                  label: const Text(
                    'تحصيل المبلغ بالكامل',
                    style: TextStyle(
                      color: AppColors.emerald,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  onPressed: () => _fillAmount(widget.remainingBalance),
                ),
                if (widget.remainingBalance >= 20)
                  ActionChip(
                    backgroundColor: AppColors.background,
                    side: const BorderSide(color: AppColors.border),
                    label: Text(
                      'النصف (${HesabatyFormatters.formatNumber(halfAmount)})',
                      style: const TextStyle(
                        color: AppColors.sky,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                    onPressed: () => _fillAmount(halfAmount),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'استلمت الفلوس في أي محفظة؟',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WalletType.values.map((wallet) {
                final selected = wallet == _receivingWallet;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  avatar: Icon(
                    wallet.icon,
                    size: 16,
                    color: selected ? AppColors.background : wallet.color,
                  ),
                  label: Text(wallet.arabicName),
                  selectedColor: wallet.color,
                  backgroundColor: AppColors.background,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppColors.background
                        : AppColors.textPrimary,
                  ),
                  side: BorderSide(
                    color: selected ? wallet.color : AppColors.border,
                  ),
                  onSelected: (_) => setState(() => _receivingWallet = wallet),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'مثال: دفعة أولى / تحويل انستاباي',
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            const Text(
              'سيتم إضافة المبلغ للمحفظة وخصمه من دين الشخص بدون احتسابه كدخل جديد.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.emerald,
                foregroundColor: AppColors.background,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text(
                'تسجيل التحصيل',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
