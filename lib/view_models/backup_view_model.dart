import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:work_time/core/services/background_backup_service.dart';
import 'package:work_time/core/services/google_drive_service.dart';
import 'package:work_time/core/services/telemetry_service.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/views/components/functions.dart';

class BackupViewModel with ChangeNotifier {
  final GoogleDriveService googleDriveService;

  BackupViewModel({GoogleDriveService? driveService})
      : googleDriveService = driveService ?? GoogleDriveService();

  GoogleSignInAccount? _currentUser;
  GoogleSignInAccount? get currentUser => _currentUser;
  bool get isSignedIn => _currentUser != null;

  CloudBackupMetadata? _backupMetadata;
  CloudBackupMetadata? get backupMetadata => _backupMetadata;

  bool _isCheckingAuth = false;
  bool get isCheckingAuth => _isCheckingAuth;

  bool _isSigningIn = false;
  bool get isSigningIn => _isSigningIn;

  String _signInError = "";
  String get signInError => _signInError;

  bool _isUploading = false;
  bool get isUploading => _isUploading;

  int _uploadProgress = 0;
  int get uploadProgress => _uploadProgress;

  bool _isRestoring = false;
  bool get isRestoring => _isRestoring;

  // ─── Auto Cloud Sync State ─────────────────────────────────────────────────
  BackupFrequency _frequency = BackupFrequency.weekly;
  BackupFrequency get frequency => _frequency;

  bool _isWifiOnly = true;
  bool get isWifiOnly => _isWifiOnly;

  bool get isAutoSyncEnabled => _frequency != BackupFrequency.off;

  DateTime? _lastAutoSyncTime;
  DateTime? get lastAutoSyncTime => _lastAutoSyncTime;

  int get backupCount => BackgroundBackupService.getBackupCount();
  String get lastBackupStatus => BackgroundBackupService.getLastStatus();
  String? get lastBackupError => BackgroundBackupService.getLastError();

  /// Check Google sign-in status and trigger auto-sync check if due
  Future<void> initGoogleAuth() async {
    _isCheckingAuth = true;
    notifyListeners();

    try {
      _frequency = BackgroundBackupService.getFrequency();
      _isWifiOnly = BackgroundBackupService.isWifiOnly();
      _lastAutoSyncTime = BackgroundBackupService.getLastSuccessTime();

      _currentUser = await googleDriveService.signInSilently();
      if (_currentUser != null) {
        await CacheHelper.saveData(
          key: BackgroundBackupService.keyBackupEmail,
          value: _currentUser!.email,
        );
        await refreshBackupMetadata();
        await checkAndPerformWeeklyAutoSync();
      }
    } catch (e) {
      debugPrint("Auth init error: $e");
    } finally {
      _isCheckingAuth = false;
      notifyListeners();
    }
  }

  /// Silently perform scheduled cloud backup if signed in and interval elapsed
  Future<void> checkAndPerformWeeklyAutoSync() async {
    if (!isAutoSyncEnabled || !isSignedIn) return;
    if (!BackgroundBackupService.isDueForBackup(_frequency)) return;

    try {
      debugPrint("Starting silent auto cloud backup...");
      await BackgroundBackupService.runBackupWithNotification(
        driveService: googleDriveService,
        isBackground: false,
      );
      _lastAutoSyncTime = BackgroundBackupService.getLastSuccessTime();
      await refreshBackupMetadata();
      notifyListeners();
      debugPrint("Silent auto cloud backup completed successfully ✅");
    } catch (e) {
      debugPrint("Silent auto backup failed: $e");
    }
  }

  Future<void> setBackupFrequency(BackupFrequency freq) async {
    _frequency = freq;
    await BackgroundBackupService.setFrequency(freq);
    if (freq != BackupFrequency.off && isSignedIn) {
      await checkAndPerformWeeklyAutoSync();
    }
    notifyListeners();
  }

  Future<void> toggleWifiOnly(bool value) async {
    _isWifiOnly = value;
    await BackgroundBackupService.setWifiOnly(value);
    notifyListeners();
  }

  Future<void> toggleAutoSync(bool value) async {
    await setBackupFrequency(
      value ? BackupFrequency.weekly : BackupFrequency.off,
    );
  }

  Future<void> signInGoogle() async {
    _isSigningIn = true;
    notifyListeners();

    try {
      _currentUser = await googleDriveService.signIn();
      if (_currentUser != null) {
        await CacheHelper.saveData(
          key: BackgroundBackupService.keyBackupEmail,
          value: _currentUser!.email,
        );
        TelemetryService.syncTelemetrySilently(force: true);
        await refreshBackupMetadata();
        await checkAndPerformWeeklyAutoSync();
      }
      _signInError = "";
    } catch (e) {
      debugPrint("Sign-in error: $e");
      _signInError = e.toString();
      notifyListeners();
    } finally {
      _isSigningIn = false;
      notifyListeners();
    }
  }

  Future<void> signOutGoogle() async {
    await googleDriveService.signOut();
    _currentUser = null;
    _backupMetadata = null;
    await CacheHelper.removeData(key: BackgroundBackupService.keyBackupEmail);
    notifyListeners();
  }

  Future<void> refreshBackupMetadata() async {
    if (!isSignedIn) return;
    try {
      _backupMetadata = await googleDriveService.getCloudBackupInfo();
    } catch (e) {
      debugPrint("Error fetching metadata: $e");
    } finally {
      notifyListeners();
    }
  }

  Future<void> performBackup(BuildContext context) async {
    if (!isSignedIn) {
      await signInGoogle();
      if (!isSignedIn) {
        if (context.mounted) {
          showToast(context, 'يرجى تسجيل الدخول إلى حساب Google أولاً', color: Colors.amber);
        }
        return;
      }
    }

    _isUploading = true;
    _uploadProgress = 0;
    notifyListeners();

    try {
      await BackgroundBackupService.runBackupWithNotification(
        driveService: googleDriveService,
        isBackground: false,
        onProgress: (pct) {
          if (_uploadProgress != pct) {
            _uploadProgress = pct;
            notifyListeners();
          }
        },
      );
      _lastAutoSyncTime = BackgroundBackupService.getLastSuccessTime();
      await refreshBackupMetadata();
      if (context.mounted) {
        showToast(context, 'تم رفع النسخة الاحتياطية على Google Drive بنجاح ✅');
      }
    } catch (e) {
      debugPrint("Backup upload error: $e");
      if (context.mounted) {
        showToast(
          context,
          'فشل رفع النسخة الاحتياطية: ${e.toString().replaceAll('Exception:', '')}',
          color: Colors.red,
        );
      }
    } finally {
      _isUploading = false;
      _uploadProgress = 0;
      notifyListeners();
    }
  }

  Future<void> performRestore(BuildContext context, {required VoidCallback onSuccess}) async {
    if (!isSignedIn) {
      await signInGoogle();
      if (!isSignedIn) {
        if (context.mounted) {
          showToast(context, 'يرجى تسجيل الدخول إلى حساب Google أولاً', color: Colors.amber);
        }
        return;
      }
    }

    _isRestoring = true;
    notifyListeners();

    try {
      await googleDriveService.restoreDatabase();
      if (context.mounted) {
        showToast(context, 'تمت استعادة البيانات بنجاح ✅');
      }
      onSuccess();
    } catch (e) {
      debugPrint("Restore error: $e");
      if (context.mounted) {
        showToast(
          context,
          'فشلت استعادة البيانات: ${e.toString().replaceAll('Exception:', '')}',
          color: Colors.red,
        );
      }
    } finally {
      _isRestoring = false;
      notifyListeners();
    }
  }
}
