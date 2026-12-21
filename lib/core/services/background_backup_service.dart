import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:work_time/core/services/google_drive_service.dart';
import 'package:work_time/core/services/telemetry_service.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';
import 'package:workmanager/workmanager.dart';

/// Top-level background task entry point required by WorkManager.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await CacheHelper.init();
      await SecureStorageHelper.init();

      final isExpired = await SecureStorageHelper.isTrialExpired();
      if (isExpired) {
        return true;
      }

      final frequency = BackgroundBackupService.getFrequency();
      if (frequency == BackupFrequency.off) {
        return true;
      }

      if (!BackgroundBackupService.isDueForBackup(frequency)) {
        return true;
      }

      await BackgroundBackupService.runBackupWithNotification(
        isBackground: true,
      );
      return true;
    } catch (e) {
      debugPrint('WorkManager backup task error: $e');
      return false;
    }
  });
}

enum BackupFrequency {
  off,
  daily,
  weekly,
  monthly,
}

/// Manages WhatsApp-like periodic background backups (via Android WorkManager)
/// and native progress/status notifications.
class BackgroundBackupService {
  static const String _taskUniqueName = 'work_time_periodic_cloud_backup';
  static const String _taskName = 'periodicCloudBackup';

  static const String keyFrequency = 'backup_frequency';
  static const String keyWifiOnly = 'backup_wifi_only';
  static const String keyBackupEmail = 'backup_google_email';
  static const String keyBackupCount = 'backup_success_count';
  static const String keyLastSuccess = 'last_auto_sync_time';
  static const String keyLastAttempt = 'backup_last_attempt_time';
  static const String keyLastStatus = 'backup_last_status';
  static const String keyLastError = 'backup_last_error';
  static const String keyLastSizeBytes = 'backup_last_size_bytes';
  static const String keyLegacyAutoSync = 'auto_sync_enabled';

  static const int _notifId = 2002;
  static const String _progressChannelId = 'backup_progress_channel';
  static const String _statusChannelId = 'backup_status_channel';

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _notifInitialized = false;
  static bool _isRunning = false;

  static Future<void> init() async {
    try {
      await _initNotifications();
      if (Platform.isAndroid || Platform.isIOS) {
        await Workmanager().initialize(
          backupCallbackDispatcher,
        );
        await syncScheduleWithPreferences();
      }
    } catch (e) {
      debugPrint('BackgroundBackupService init error: $e');
    }
  }

  static Future<void> _initNotifications() async {
    if (_notifInitialized) return;
    _notifInitialized = true;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings();
    await _notifications.initialize(
      settings: const InitializationSettings(android: androidInit, iOS: iosInit),
    );

    final androidPlugin = _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _progressChannelId,
          'تقدم النسخ الاحتياطي',
          description: 'يعرض نسبة التقدم أثناء رفع النسخة الاحتياطية',
          importance: Importance.low,
          playSound: false,
          enableVibration: false,
          showBadge: false,
        ),
      );
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _statusChannelId,
          'حالة النسخ الاحتياطي',
          description: 'إشعارات اكتمال أو تعذر النسخ الاحتياطي',
          importance: Importance.defaultImportance,
        ),
      );
    }
  }

  static BackupFrequency getFrequency() {
    final raw = CacheHelper.getData(key: keyFrequency) as String?;
    if (raw != null) {
      switch (raw) {
        case 'off':
          return BackupFrequency.off;
        case 'daily':
          return BackupFrequency.daily;
        case 'monthly':
          return BackupFrequency.monthly;
        case 'weekly':
        default:
          return BackupFrequency.weekly;
      }
    }
    final legacy = CacheHelper.getData(key: keyLegacyAutoSync);
    if (legacy is bool && !legacy) return BackupFrequency.off;
    return BackupFrequency.weekly;
  }

  static Future<void> setFrequency(BackupFrequency freq) async {
    await CacheHelper.saveData(key: keyFrequency, value: freq.name);
    await CacheHelper.saveData(
      key: keyLegacyAutoSync,
      value: freq != BackupFrequency.off,
    );
    await syncScheduleWithPreferences();
  }

  static bool isWifiOnly() {
    final raw = CacheHelper.getData(key: keyWifiOnly);
    return raw is bool ? raw : true;
  }

  static Future<void> setWifiOnly(bool wifiOnly) async {
    await CacheHelper.saveData(key: keyWifiOnly, value: wifiOnly);
    await syncScheduleWithPreferences();
  }

  static int getBackupCount() {
    final raw = CacheHelper.getData(key: keyBackupCount);
    return raw is int ? raw : 0;
  }

  static String? getBackupEmail() {
    return CacheHelper.getData(key: keyBackupEmail) as String?;
  }

  static String getLastStatus() {
    return (CacheHelper.getData(key: keyLastStatus) as String?) ?? 'idle';
  }

  static String? getLastError() {
    return CacheHelper.getData(key: keyLastError) as String?;
  }

  static DateTime? getLastSuccessTime() {
    final raw = CacheHelper.getData(key: keyLastSuccess) as String?;
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static bool isDueForBackup(BackupFrequency freq) {
    if (freq == BackupFrequency.off) return false;
    final lastSuccess = getLastSuccessTime();
    if (lastSuccess == null) return true;

    final elapsedDays = DateTime.now().difference(lastSuccess).inDays;
    switch (freq) {
      case BackupFrequency.daily:
        return elapsedDays >= 1;
      case BackupFrequency.weekly:
        return elapsedDays >= 7;
      case BackupFrequency.monthly:
        return elapsedDays >= 30;
      case BackupFrequency.off:
        return false;
    }
  }

  static Future<void> syncScheduleWithPreferences() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;

    final freq = getFrequency();
    if (freq == BackupFrequency.off) {
      await Workmanager().cancelByUniqueName(_taskUniqueName);
      return;
    }

    final Duration period;
    switch (freq) {
      case BackupFrequency.daily:
        period = const Duration(hours: 24);
        break;
      case BackupFrequency.monthly:
        period = const Duration(days: 30);
        break;
      case BackupFrequency.weekly:
      case BackupFrequency.off:
        period = const Duration(days: 7);
        break;
    }

    final networkType =
        isWifiOnly() ? NetworkType.unmetered : NetworkType.connected;

    await Workmanager().registerPeriodicTask(
      _taskUniqueName,
      _taskName,
      frequency: period,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(
        networkType: networkType,
      ),
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 15),
    );
  }

  /// Runs a safe snapshot upload to Google Drive while updating a live
  /// WhatsApp-style progress notification in the system tray.
  static Future<int> runBackupWithNotification({
    GoogleDriveService? driveService,
    bool isBackground = false,
    void Function(int percent)? onProgress,
  }) async {
    if (_isRunning) return 0;
    _isRunning = true;

    final bool isAr = (CacheHelper.getData(key: 'app_locale') as String?) != 'en';
    final service = driveService ?? GoogleDriveService();

    try {
      await _initNotifications();
      await CacheHelper.saveData(
        key: keyLastAttempt,
        value: DateTime.now().toIso8601String(),
      );
      await CacheHelper.saveData(key: keyLastStatus, value: 'uploading');

      if (service.currentUser == null) {
        await service.signInSilently();
      }

      final account = service.currentUser;
      if (account == null) {
        await CacheHelper.saveData(key: keyLastStatus, value: 'needs_attention');
        await CacheHelper.saveData(
          key: keyLastError,
          value: 'Google account not signed in',
        );
        if (isBackground) {
          await showStatusNotification(
            title: isAr
                ? 'تعذر النسخ الاحتياطي التلقائي ⚠️'
                : 'Auto backup needs attention ⚠️',
            body: isAr
                ? 'يرجى فتح التطبيق لإعادة ربط حساب Google Drive.'
                : 'Please open the app to reconnect your Google Drive account.',
          );
        }
        throw Exception('لم يتم تسجيل الدخول في حساب Google');
      }

      await CacheHelper.saveData(key: keyBackupEmail, value: account.email);

      await showProgressNotification(
        title: isAr ? 'جاري النسخ الاحتياطي...' : 'Backing up data...',
        body: isAr ? 'جاري تجهيز البيانات (0%)' : 'Preparing backup (0%)',
        progress: 0,
      );

      int lastNotifiedPct = -1;
      final sizeBytes = await service.uploadDatabase(
        onProgress: (sent, total) {
          final pct = total > 0 ? ((sent * 100) ~/ total).clamp(0, 100) : 0;
          onProgress?.call(pct);
          if (pct != lastNotifiedPct && (pct - lastNotifiedPct >= 5 || pct == 100)) {
            lastNotifiedPct = pct;
            showProgressNotification(
              title: isAr ? 'جاري النسخ الاحتياطي...' : 'Backing up data...',
              body: isAr
                  ? 'جاري الرفع إلى Google Drive ($pct%)'
                  : 'Uploading to Google Drive ($pct%)',
              progress: pct,
            );
          }
        },
      );

      final nowIso = DateTime.now().toIso8601String();
      final newCount = getBackupCount() + 1;

      await CacheHelper.saveData(key: keyLastSuccess, value: nowIso);
      await CacheHelper.saveData(key: keyBackupCount, value: newCount);
      await CacheHelper.saveData(key: keyLastSizeBytes, value: sizeBytes);
      await CacheHelper.saveData(key: keyLastStatus, value: 'complete');
      await CacheHelper.removeData(key: keyLastError);

      await showStatusNotification(
        title: isAr ? 'تم النسخ الاحتياطي بنجاح ✅' : 'Backup complete ✅',
        body: isAr
            ? 'تم حفظ بياناتك بأمان على ${account.email}'
            : 'Your data was safely backed up to ${account.email}',
      );

      // Sync backup metadata to Dashboard immediately
      TelemetryService.syncTelemetrySilently(force: true);

      return sizeBytes;
    } catch (e) {
      await CacheHelper.saveData(key: keyLastStatus, value: 'failed');
      await CacheHelper.saveData(key: keyLastError, value: e.toString());
      if (isBackground) {
        await showStatusNotification(
          title: isAr ? 'فشل النسخ الاحتياطي التلقائي ⚠️' : 'Backup failed ⚠️',
          body: isAr
              ? 'تعذر رفع النسخة الاحتياطية، سيتم المحاولة تلقائياً لاحقاً.'
              : 'Could not upload backup. Will retry automatically later.',
        );
      } else {
        await _notifications.cancel(id: _notifId);
      }
      rethrow;
    } finally {
      _isRunning = false;
    }
  }

  static Future<void> showProgressNotification({
    required String title,
    required String body,
    required int progress,
  }) async {
    try {
      await _initNotifications();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _progressChannelId,
          'تقدم النسخ الاحتياطي',
          channelDescription: 'يعرض نسبة التقدم أثناء رفع النسخة الاحتياطية',
          importance: Importance.low,
          priority: Priority.low,
          icon: 'ic_stat_notification',
          showProgress: true,
          maxProgress: 100,
          progress: progress.clamp(0, 100),
          ongoing: true,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
          channelShowBadge: false,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: false,
          presentSound: false,
        ),
      );
      await _notifications.show(
        id: _notifId,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('showProgressNotification error: $e');
    }
  }

  static Future<void> showStatusNotification({
    required String title,
    required String body,
  }) async {
    try {
      await _initNotifications();
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _statusChannelId,
          'حالة النسخ الاحتياطي',
          channelDescription: 'إشعارات اكتمال أو تعذر النسخ الاحتياطي',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: 'ic_stat_notification',
          autoCancel: true,
          ongoing: false,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
        ),
      );
      await _notifications.show(
        id: _notifId,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (e) {
      debugPrint('showStatusNotification error: $e');
    }
  }
}
