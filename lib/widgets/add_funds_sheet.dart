import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';

/// Quick modal sheet to add starting cash or top up any specific wallet.
class AddFundsSheet extends ConsumerStatefulWidget {
  const AddFundsSheet({
    super.key,
    this.initialWallet,
  });

  final WalletType? initialWallet;

  static Future<void> show(
    BuildContext context, {
    WalletType? initialWallet,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddFundsSheet(initialWallet: initialWallet),
    );
  }

  @override
  ConsumerState<AddFundsSheet> createState() => _AddFundsSheetState();
}

class _AddFundsSheetState extends ConsumerState<AddFundsSheet> {
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  late WalletType _selectedWallet;
  String? _errorText;

  static const List<int> _quickAmounts = <int>[500, 1000, 2000, 5000];

  @override
  void initState() {
    super.initState();
    _selectedWallet =
        widget.initialWallet ?? ref.read(hesabatyProvider).defaultWallet;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final normalized = _amountController.text.trim().replaceAll(',', '');
    final amount = double.tryParse(normalized);
    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'اكتب مبلغ صحيح أكبر من صفر');
      return;
    }

    await ref.read(hesabatyProvider.notifier).addFunds(
          walletType: _selectedWallet,
          amount: amount,
          note: _noteController.text,
        );

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'تمت إضافة ${HesabatyFormatters.formatEgp(amount)} إلى ${_selectedWallet.arabicName}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
            const Row(
              children: [
                Icon(Icons.add_card_rounded, color: AppColors.emerald),
                SizedBox(width: 8),
                Text(
                  'إضافة رصيد للمحفظة',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'اختر المحفظة',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WalletType.values.map((wallet) {
                final isSelected = wallet == _selectedWallet;
                return ChoiceChip(
                  selected: isSelected,
                  onSelected: (_) => setState(() => _selectedWallet = wallet),
                  avatar: Icon(
                    wallet.icon,
                    size: 16,
                    color: isSelected ? AppColors.background : wallet.color,
                  ),
                  label: Text(wallet.arabicName),
                  selectedColor: wallet.color,
                  backgroundColor: AppColors.background,
                  labelStyle: TextStyle(
                    color: isSelected
                        ? AppColors.background
                        : AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  side: BorderSide(
                    color: isSelected ? wallet.color : AppColors.border,
                  ),
                );
              }).toList(),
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
                labelText: 'المبلغ (ج.م)',
                hintText: 'مثال: 5000',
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
              children: _quickAmounts.map((amt) {
                return ActionChip(
                  backgroundColor: AppColors.background,
                  side: const BorderSide(color: AppColors.border),
                  label: Text(
                    '+${HesabatyFormatters.formatNumber(amt.toDouble())}',
                    style: const TextStyle(
                      color: AppColors.emerald,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _amountController.text = amt.toString();
                      _errorText = null;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'مثال: رصيد أول الشهر / تحويل',
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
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
                'إضافة الرصيد',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
