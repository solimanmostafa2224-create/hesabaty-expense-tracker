import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:workmanager/workmanager.dart';

import 'storage_service.dart';

const String kBackupFileName = 'hesabaty_backup.json';
const String kAutoBackupTaskName = 'hesabaty_daily_backup';
const String kAutoBackupUniqueName = 'hesabaty_daily_backup_unique';

/// Background Workmanager entrypoint executing silent 24h Google Drive sync.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != kAutoBackupTaskName) return true;
    WidgetsFlutterBinding.ensureInitialized();

    final storage = StorageService();
    try {
      await storage.init();
      if (!storage.autoBackupEnabled) return true;

      final backupService = BackupService(storage);
      await backupService.silentBackgroundSync();
      return true;
    } catch (_) {
      // Return true or false; Workmanager retries on failure if false,
      // but silent sync skips gracefully when signed out or offline.
      return true;
    } finally {
      await storage.close();
    }
  });
}

class _GoogleAuthClient extends http.BaseClient {
  _GoogleAuthClient(this._headers);

  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}

class SignInBackupCheckResult {
  const SignInBackupCheckResult({
    required this.success,
    this.email,
    this.hasRemoteBackup = false,
    this.remoteModifiedTime,
    this.errorMessage,
  });

  final bool success;
  final String? email;
  final bool hasRemoteBackup;
  final DateTime? remoteModifiedTime;
  final String? errorMessage;
}

class BackupOperationResult {
  const BackupOperationResult({
    required this.success,
    required this.message,
    this.timestamp,
  });

  final bool success;
  final String message;
  final DateTime? timestamp;
}

/// Manages Google Sign-In (`drive.appdata` scope), compressed JSON backups on
/// Google Drive, instant restore, and periodic 24h Workmanager background sync.
class BackupService {
  BackupService(
    this._storage, {
    GoogleSignIn? googleSignIn,
  }) : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              scopes: <String>[
                'email',
                drive.DriveApi.driveAppdataScope,
              ],
            );

  final StorageService _storage;
  final GoogleSignIn _googleSignIn;

  /// Attempts silent sign-in on startup if user previously connected Google.
  Future<String?> tryRestoreSession() async {
    try {
      final account = await _googleSignIn.signInSilently();
      if (account != null) {
        await _storage.setSignedInEmail(account.email);
        return account.email;
      }
    } catch (_) {
      // Offline or unconfigured OAuth: stay silent.
    }
    return _storage.signedInEmail;
  }

  /// Signs in with Google One-Tap and checks if a backup already exists in
  /// `appDataFolder` (for seamless restore on a new phone).
  Future<SignInBackupCheckResult> signInAndCheckBackup() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        return const SignInBackupCheckResult(
          success: false,
          errorMessage: 'تم إلغاء تسجيل الدخول بحساب جوجل',
        );
      }

      await _storage.setSignedInEmail(account.email);
      if (_storage.autoBackupEnabled) {
        await scheduleDailyAutoBackup();
      }

      final remoteFile = await _findBackupFile(account);
      return SignInBackupCheckResult(
        success: true,
        email: account.email,
        hasRemoteBackup: remoteFile != null,
        remoteModifiedTime: remoteFile?.modifiedTime?.toLocal(),
      );
    } catch (e) {
      return SignInBackupCheckResult(
        success: false,
        errorMessage: _friendlyErrorMessage(e),
      );
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await _storage.setSignedInEmail(null);
    await cancelAutoBackup();
  }

  /// Uploads a compressed JSON backup (`hesabaty_backup.json`) to Drive `appDataFolder`.
  Future<BackupOperationResult> backupNow() async {
    try {
      final account =
          _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
      if (account == null) {
        return const BackupOperationResult(
          success: false,
          message: 'سجل الدخول بحساب جوجل أولاً للنسخ الاحتياطي',
        );
      }

      final bytes = _storage.exportCompressedBackupBytes();
      await _uploadBytes(account, Uint8List.fromList(bytes));
      final now = DateTime.now();
      await _storage.setLastBackupAt(now);
      await _storage.setSignedInEmail(account.email);

      return BackupOperationResult(
        success: true,
        message: 'تم رفع النسخة الاحتياطية على جوجل درايف بنجاح',
        timestamp: now,
      );
    } catch (e) {
      return BackupOperationResult(
        success: false,
        message: _friendlyErrorMessage(e),
      );
    }
  }

  /// Downloads and restores `hesabaty_backup.json` from Drive `appDataFolder`.
  Future<BackupOperationResult> restoreFromDrive() async {
    try {
      final account =
          _googleSignIn.currentUser ?? await _googleSignIn.signInSilently();
      if (account == null) {
        return const BackupOperationResult(
          success: false,
          message: 'سجل الدخول بحساب جوجل أولاً للاستعادة',
        );
      }

      final authHeaders = await account.authHeaders;
      final client = _GoogleAuthClient(authHeaders);
      try {
        final driveApi = drive.DriveApi(client);
        final remote = await _findBackupFileWithApi(driveApi);
        if (remote == null || remote.id == null) {
          return const BackupOperationResult(
            success: false,
            message: 'لا توجد نسخة احتياطية محفوظة على جوجل درايف لهذا الحساب',
          );
        }

        final media = await driveApi.files.get(
          remote.id!,
          downloadOptions: drive.DownloadOptions.fullMedia,
        ) as drive.Media;

        final chunks = <int>[];
        await for (final chunk in media.stream) {
          chunks.addAll(chunk);
        }

        await _storage.importBackupBytes(chunks);
        return BackupOperationResult(
          success: true,
          message: 'تمت استعادة جميع المحافظ والمصروفات بنجاح',
          timestamp: DateTime.now(),
        );
      } finally {
        client.close();
      }
    } catch (e) {
      return BackupOperationResult(
        success: false,
        message: _friendlyErrorMessage(e),
      );
    }
  }

  /// Called by Workmanager every 24h when internet is available.
  Future<void> silentBackgroundSync() async {
    final account = await _googleSignIn.signInSilently();
    if (account == null) return;
    final bytes = _storage.exportCompressedBackupBytes();
    await _uploadBytes(account, Uint8List.fromList(bytes));
    await _storage.setLastBackupAt(DateTime.now());
  }

  /// Registers periodic 24-hour background sync constrained to network connectivity.
  Future<void> scheduleDailyAutoBackup() async {
    await Workmanager().registerPeriodicTask(
      kAutoBackupUniqueName,
      kAutoBackupTaskName,
      frequency: const Duration(hours: 24),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
    );
  }

  Future<void> cancelAutoBackup() async {
    await Workmanager().cancelByUniqueName(kAutoBackupUniqueName);
  }

  Future<drive.File?> _findBackupFile(GoogleSignInAccount account) async {
    final authHeaders = await account.authHeaders;
    final client = _GoogleAuthClient(authHeaders);
    try {
      final driveApi = drive.DriveApi(client);
      return await _findBackupFileWithApi(driveApi);
    } finally {
      client.close();
    }
  }

  Future<drive.File?> _findBackupFileWithApi(drive.DriveApi driveApi) async {
    final list = await driveApi.files.list(
      spaces: 'appDataFolder',
      q: "name = '$kBackupFileName' and trashed = false",
      $fields: 'files(id, name, modifiedTime)',
    );
    final files = list.files;
    if (files == null || files.isEmpty) return null;
    return files.first;
  }

  Future<void> _uploadBytes(
    GoogleSignInAccount account,
    Uint8List bytes,
  ) async {
    final authHeaders = await account.authHeaders;
    final client = _GoogleAuthClient(authHeaders);
    try {
      final driveApi = drive.DriveApi(client);
      final existing = await _findBackupFileWithApi(driveApi);
      final media = drive.Media(
        Stream<List<int>>.value(bytes),
        bytes.length,
        contentType: 'application/gzip',
      );

      if (existing != null && existing.id != null) {
        await driveApi.files.update(
          drive.File()..name = kBackupFileName,
          existing.id!,
          uploadMedia: media,
        );
      } else {
        final fileMetadata = drive.File()
          ..name = kBackupFileName
          ..parents = <String>['appDataFolder'];
        await driveApi.files.create(fileMetadata, uploadMedia: media);
      }
    } finally {
      client.close();
    }
  }

  String _friendlyErrorMessage(Object error) {
    final raw = error.toString();
    if (raw.contains('network_error') || raw.contains('SocketException')) {
      return 'تعذر الاتصال بالإنترنت. تأكد من اتصالك وحاول مرة أخرى.';
    }
    if (raw.contains('ApiException: 10') || raw.contains('DEVELOPER_ERROR')) {
      return 'تأكد من إعداد OAuth SHA-1 في Google Cloud Console لهذا التطبيق.';
    }
    return 'حدث خطأ أثناء المزامنة مع جوجل درايف. حاول لاحقاً.';
  }
}
