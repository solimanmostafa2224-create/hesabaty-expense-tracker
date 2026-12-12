import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import 'core/theme.dart';
import 'providers/hesabaty_providers.dart';
import 'screens/main_shell.dart';
import 'services/backup_service.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final storage = StorageService();
  await storage.init();

  await Workmanager().initialize(callbackDispatcher);
  final backupService = BackupService(storage);
  unawaited(backupService.tryRestoreSession());
  if (storage.autoBackupEnabled && storage.signedInEmail != null) {
    unawaited(backupService.scheduleDailyAutoBackup());
  }

  runApp(
    ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(storage),
      ],
      child: const HesabatyApp(),
    ),
  );
}

/// Root MaterialApp configured for Egyptian Arabic RTL dark mode.
class HesabatyApp extends StatelessWidget {
  const HesabatyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'حساباتي',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      locale: const Locale('ar', 'EG'),
      supportedLocales: const <Locale>[
        Locale('ar', 'EG'),
        Locale('ar'),
      ],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const MainShell(),
    );
  }
}
