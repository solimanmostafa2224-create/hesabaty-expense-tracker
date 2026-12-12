import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';
import '../services/voice_parser_service.dart';

/// Egyptian Arabic voice-to-expense/loan/collection modal sheet with live
/// recognition, manual text fallback, and editable parsed confirmation.
class VoiceExpenseSheet extends ConsumerStatefulWidget {
  const VoiceExpenseSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const VoiceExpenseSheet(),
    );
  }

  @override
  ConsumerState<VoiceExpenseSheet> createState() => _VoiceExpenseSheetState();
}

class _VoiceExpenseSheetState extends ConsumerState<VoiceExpenseSheet> {
  final VoiceInputService _voiceService = VoiceInputService();
  final TextEditingController _transcriptController = TextEditingController();

  bool _isListening = false;
  bool _isInitializing = false;
  bool _permanentlyDenied = false;
  String? _statusMessage;
  List<ParsedExpenseDraft> _drafts = <ParsedExpenseDraft>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startVoiceCapture());
  }

  @override
  void dispose() {
    _voiceService.stopListening();
    _transcriptController.dispose();
    super.dispose();
  }

  Future<void> _startVoiceCapture() async {
    if (_isInitializing || _isListening) return;
    setState(() {
      _isInitializing = true;
      _statusMessage = null;
      _permanentlyDenied = false;
    });

    final initResult = await _voiceService.ensureReady();
    if (!mounted) return;

    if (!initResult.ready) {
      setState(() {
        _isInitializing = false;
        _isListening = false;
        _permanentlyDenied = initResult.permanentlyDenied;
        _statusMessage = initResult.errorMessage;
      });
      return;
    }

    setState(() {
      _isInitializing = false;
      _isListening = true;
      _statusMessage = 'بتسمعك دلوقتي... اتكلم بالعامية المصرية';
    });

    await _voiceService.startListening(
      onResult: (words, isFinal) {
        if (!mounted) return;
        _transcriptController.text = words;
        _reparse(words);
        if (isFinal) {
          setState(() {
            _isListening = false;
            _statusMessage = words.trim().isEmpty
                ? 'لم يتم التقاط كلام واضح، جرب تاني أو اكتب الجملة.'
                : 'راجع المعاملات قبل الحفظ';
          });
        }
      },
    );
  }

  Future<void> _stopVoiceCapture() async {
    await _voiceService.stopListening();
    if (!mounted) return;
    setState(() {
      _isListening = false;
      if (_transcriptController.text.trim().isNotEmpty) {
        _statusMessage = 'راجع المعاملات قبل الحفظ';
      }
    });
  }

  void _reparse(String text) {
    final defaultWallet = ref.read(hesabatyProvider).defaultWallet;
    final parsed = EgyptianVoiceParser.parse(
      text,
      defaultWallet: defaultWallet,
    );
    setState(() {
      _drafts = parsed;
    });
  }

  Future<void> _saveAll() async {
    final validDrafts =
        _drafts.where((d) => d.amount > 0 && d.title.trim().isNotEmpty).toList();
    if (validDrafts.isEmpty) return;

    await ref.read(hesabatyProvider.notifier).addParsedDrafts(validDrafts);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم حفظ ${validDrafts.length} معاملات بنجاح'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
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
              const SizedBox(height: 14),
              Row(
                children: [
                  GestureDetector(
                    onTap: _isListening ? _stopVoiceCapture : _startVoiceCapture,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isListening
                            ? AppColors.rose.withValues(alpha: 0.2)
                            : AppColors.emerald.withValues(alpha: 0.16),
                        border: Border.all(
                          color:
                              _isListening ? AppColors.rose : AppColors.emerald,
                          width: 2,
                        ),
                      ),
                      child: _isInitializing
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              _isListening
                                  ? Icons.stop_rounded
                                  : Icons.mic_rounded,
                              color: _isListening
                                  ? AppColors.rose
                                  : AppColors.emerald,
                              size: 26,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'إضافة مصاريف وسلف بالصوت',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _statusMessage ??
                              'مثال: سلفت أحمد 500 جنيه أو تحصيل من أحمد 200 جنيه',
                          style: TextStyle(
                            fontSize: 12,
                            color: _permanentlyDenied
                                ? AppColors.rose
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_permanentlyDenied) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: openAppSettings,
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: const Text('فتح إعدادات الأذونات'),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _transcriptController,
                maxLines: 3,
                minLines: 2,
                decoration: InputDecoration(
                  labelText: 'النص الملتقط (أو اكتب جملة بالعامية)',
                  hintText:
                      'جبت حاجة ب 50 وسلفت أحمد 500 جنيه وأحمد رجعلي 200',
                  suffixIcon: IconButton(
                    tooltip: 'تحليل النص',
                    onPressed: () => _reparse(_transcriptController.text),
                    icon: const Icon(
                      Icons.auto_awesome_rounded,
                      color: AppColors.sky,
                    ),
                  ),
                ),
                onChanged: _reparse,
              ),
              const SizedBox(height: 14),
              if (_drafts.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'المعاملات المستخرجة (${_drafts.length})',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      HesabatyFormatters.formatEgp(
                        _drafts.fold<double>(0.0, (s, d) => s + d.amount),
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...List<Widget>.generate(_drafts.length, (index) {
                  return _EditableDraftCard(
                    draft: _drafts[index],
                    onChanged: (updated) {
                      setState(() {
                        _drafts = List<ParsedExpenseDraft>.from(_drafts)
                          ..[index] = updated;
                      });
                    },
                    onRemove: () {
                      setState(() {
                        _drafts = List<ParsedExpenseDraft>.from(_drafts)
                          ..removeAt(index);
                      });
                    },
                  );
                }),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _saveAll,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.emerald,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.done_all_rounded),
                  label: Text(
                    'حفظ الكل (${_drafts.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ] else if (_transcriptController.text.trim().isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text(
                    'لم يتم التعرف على مبلغ واضح بعد. اكتب رقم المبلغ بجانب الصنف (مثال: سلفت أحمد 500).',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EditableDraftCard extends StatelessWidget {
  const _EditableDraftCard({
    required this.draft,
    required this.onChanged,
    required this.onRemove,
  });

  final ParsedExpenseDraft draft;
  final ValueChanged<ParsedExpenseDraft> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final borderColor =
        draft.isCollection ? AppColors.emerald : draft.expenseType.color;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  key: ValueKey(
                    'title_${draft.rawClause}_${draft.isCollection}',
                  ),
                  initialValue: draft.title,
                  decoration: InputDecoration(
                    labelText: draft.isCollection ? 'ملاحظة التحصيل' : 'البند',
                    isDense: true,
                  ),
                  onChanged: (v) => onChanged(draft.copyWith(title: v)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  key: ValueKey('amt_${draft.rawClause}_${draft.amount}'),
                  initialValue: HesabatyFormatters.formatNumber(draft.amount)
                      .replaceAll(',', ''),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'المبلغ',
                    suffixText: 'ج.م',
                    isDense: true,
                  ),
                  onChanged: (v) {
                    final parsed = double.tryParse(v);
                    if (parsed != null) {
                      onChanged(draft.copyWith(amount: parsed));
                    }
                  },
                ),
              ),
              IconButton(
                onPressed: onRemove,
                tooltip: 'إزالة',
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.rose,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...ExpenseType.values.map((type) {
                final selected = !draft.isCollection && type == draft.expenseType;
                return ChoiceChip(
                  selected: selected,
                  label: Text(type.shortName),
                  selectedColor: type.color,
                  backgroundColor: AppColors.surface,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppColors.background : AppColors.textPrimary,
                  ),
                  side: BorderSide(
                    color: selected ? type.color : AppColors.border,
                  ),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    onChanged(
                      draft.copyWith(
                        isCollection: false,
                        expenseType: type,
                        clearPersonName: type != ExpenseType.loan &&
                            type != ExpenseType.others,
                      ),
                    );
                  },
                );
              }),
              ChoiceChip(
                selected: draft.isCollection,
                label: const Text('تحصيل سلفة'),
                selectedColor: AppColors.emerald,
                backgroundColor: AppColors.surface,
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: draft.isCollection
                      ? AppColors.background
                      : AppColors.emerald,
                ),
                side: BorderSide(
                  color: draft.isCollection
                      ? AppColors.emerald
                      : AppColors.border,
                ),
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  onChanged(
                    draft.copyWith(
                      isCollection: true,
                      expenseType: ExpenseType.loan,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: WalletType.values.map((wallet) {
              final selected = wallet == draft.walletType;
              return ChoiceChip(
                selected: selected,
                label: Text(wallet.shortName),
                selectedColor: wallet.color,
                backgroundColor: AppColors.surface,
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.background : AppColors.textPrimary,
                ),
                side: BorderSide(
                  color: selected ? wallet.color : AppColors.border,
                ),
                visualDensity: VisualDensity.compact,
                onSelected: (_) =>
                    onChanged(draft.copyWith(walletType: wallet)),
              );
            }).toList(),
          ),
          if (draft.isCollection ||
              draft.expenseType == ExpenseType.loan ||
              draft.expenseType == ExpenseType.others) ...[
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('person_${draft.rawClause}_${draft.personName}'),
              initialValue: draft.personName ?? '',
              decoration: InputDecoration(
                labelText: (draft.isCollection ||
                        draft.expenseType == ExpenseType.loan)
                    ? 'اسم الشخص *'
                    : 'اسم الشخص (اختياري)',
                hintText: 'مثال: أحمد',
                isDense: true,
              ),
              onChanged: (v) => onChanged(draft.copyWith(personName: v)),
            ),
          ],
        ],
      ),
    );
  }
}
