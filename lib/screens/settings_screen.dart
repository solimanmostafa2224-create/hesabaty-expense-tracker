import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/wallet_model.dart';
import '../providers/hesabaty_providers.dart';

/// Settings & Google Drive Cloud Backup screen (`الإعدادات والنسخ`).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _handleSignIn(BuildContext context, WidgetRef ref) async {
    final storage = ref.read(storageServiceProvider);
    final hadLocalData = storage.hasAnyLocalData;
    final notifier = ref.read(hesabatyProvider.notifier);

    final result = await notifier.signInWithGoogle();
    if (!context.mounted) return;

    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.errorMessage ?? 'تعذر تسجيل الدخول بحساب جوجل'),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم ربط حساب ${result.email ?? ''} بنجاح'),
      ),
    );

    if (result.hasRemoteBackup && !hadLocalData) {
      final shouldRestore = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('لقينا نسخة احتياطية على جوجل درايف'),
          content: Text(
            result.remoteModifiedTime != null
                ? 'تم العثور على نسخة محفوظة بتاريخ ${HesabatyFormatters.formatArabicDateTime(result.remoteModifiedTime!)}. تحب تستعيد بياناتك دلوقتي؟'
                : 'تم العثور على نسخة احتياطية سابقة. تحب تستعيد بياناتك دلوقتي؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('لاحقاً'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.emerald,
                foregroundColor: AppColors.background,
              ),
              child: const Text('استعادة الآن'),
            ),
          ],
        ),
      );

      if (shouldRestore == true && context.mounted) {
        final restoreRes = await notifier.restoreFromDrive();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(restoreRes.message)),
          );
        }
      }
    }
  }

  Future<void> _handleBackupNow(BuildContext context, WidgetRef ref) async {
    final res = await ref.read(hesabatyProvider.notifier).backupNow();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  Future<void> _handleRestore(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استعادة من جوجل درايف'),
        content: const Text(
          'سيتم استبدال البيانات الحالية على الجهاز بالنسخة المحفوظة في جوجل درايف. هل تريد المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.sky,
              foregroundColor: AppColors.background,
            ),
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final res = await ref.read(hesabatyProvider.notifier).restoreFromDrive();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(hesabatyProvider);
    final isSignedIn = state.signedInEmail != null;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          sliver: SliverList.list(
            children: [
              const Text(
                'الإعدادات والنسخ الاحتياطي',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'بياناتك شغالة أوفلاين بالكامل على جهازك، ومع النسخ الاحتياطي تقدر تنقلها في أي وقت.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),

              // Google Drive Backup Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.sky.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.cloud_sync_rounded,
                            color: AppColors.sky,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'النسخ الاحتياطي على جوجل درايف',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isSignedIn
                                    ? state.signedInEmail!
                                    : 'غير متصل بحساب جوجل',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isSignedIn
                                      ? AppColors.emerald
                                      : AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (state.isSyncing)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 16,
                            color: AppColors.emerald,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              HesabatyFormatters.formatBackupStatus(
                                state.lastBackupAt,
                              ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!isSignedIn)
                      FilledButton.icon(
                        onPressed: state.isSyncing
                            ? null
                            : () => _handleSignIn(context, ref),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.sky,
                          foregroundColor: AppColors.background,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.login_rounded),
                        label: const Text(
                          'تسجيل الدخول بحساب جوجل (One-Tap)',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      )
                    else ...[
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: state.isSyncing
                                  ? null
                                  : () => _handleBackupNow(context, ref),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.emerald,
                                foregroundColor: AppColors.background,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.cloud_upload_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'نسخ احتياطي الآن',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: state.isSyncing
                                  ? null
                                  : () => _handleRestore(context, ref),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.sky,
                                side: const BorderSide(color: AppColors.sky),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.cloud_download_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'استعادة من جوجل درايف',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton.icon(
                          onPressed: state.isSyncing
                              ? null
                              : () => ref
                                  .read(hesabatyProvider.notifier)
                                  .signOutGoogle(),
                          icon: const Icon(
                            Icons.logout_rounded,
                            size: 16,
                            color: AppColors.rose,
                          ),
                          label: const Text(
                            'فصل حساب جوجل',
                            style: TextStyle(
                              color: AppColors.rose,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const Divider(color: AppColors.border, height: 22),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: state.autoBackupEnabled,
                        activeTrackColor: AppColors.emerald,
                        title: const Text(
                          'نسخ احتياطي تلقائي كل 24 ساعة',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: const Text(
                          'مزامنة صامتة في الخلفية لملف hesabaty_backup.json داخل مجلد التطبيق المخفي.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        onChanged: (val) => ref
                            .read(hesabatyProvider.notifier)
                            .setAutoBackupEnabled(val),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Default Wallet Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المحفظة الافتراضية للإضافة السريعة والصوت',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: WalletType.values.map((wallet) {
                        final selected = wallet == state.defaultWallet;
                        return ChoiceChip(
                          selected: selected,
                          label: Text(wallet.arabicName),
                          avatar: Icon(
                            wallet.icon,
                            size: 16,
                            color: selected
                                ? AppColors.background
                                : wallet.color,
                          ),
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
                          onSelected: (_) => ref
                              .read(hesabatyProvider.notifier)
                              .setDefaultWallet(wallet),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // App Info Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.shield_outlined, color: AppColors.emerald),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'حساباتي (Hesabaty) • v1.0.0',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'النسخ الاحتياطي يستخدم نطاق drive.appdata المخفي فقط ولا يصل لأي ملفات أخرى على حسابك.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
