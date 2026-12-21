import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'in_app_message_service.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';
import 'package:work_time/data/repositories/database_handler.dart';

/// خدمة المزامنة والإحصائيات الصامتة لتتبع عدد المستخدمين والعمال
class TelemetryService {
  static const String _keyUuid = 'app_user_uuid';
  static const String _keyLastSync = 'last_telemetry_sync';
  static const String _keyFirstSeen = 'app_first_seen_date';
  static const String _firebaseDbUrl = 'https://worktime-33fa5-default-rtdb.firebaseio.com';

  /// توليد أو استرجاع الـ UUID الدائم للجهاز
  static String getOrCreateUuid() {
    try {
      String? uuid = CacheHelper.getData(key: _keyUuid) as String?;
      if (uuid == null || uuid.isEmpty) {
        uuid = _generateUuidV4();
        CacheHelper.saveData(key: _keyUuid, value: uuid);
      }
      return uuid;
    } catch (e) {
      debugPrint('Error getting UUID: $e');
      return _generateUuidV4();
    }
  }

  /// مزامنة صامتة كل 24 ساعة بدون إزعاج المستخدم أو التأثير على سرعة التطبيق
  static Future<void> syncTelemetrySilently({bool force = false}) async {
    try {
      final now = DateTime.now();

      // التحقق مما إذا تم التزامن خلال آخر 24 ساعة (ما لم يتم فرض التزامن)
      if (!force) {
        final String? lastSyncStr = CacheHelper.getData(key: _keyLastSync) as String?;
        if (lastSyncStr != null) {
          final lastSync = DateTime.tryParse(lastSyncStr);
          if (lastSync != null && now.difference(lastSync).inHours < 24) {
            debugPrint('Telemetry already synced within 24 hours.');
            return;
          }
        }
      }

      final uuid = getOrCreateUuid();

      // حفظ تاريخ أول فتح إن لم يكن محفوظاً
      String? firstSeen = CacheHelper.getData(key: _keyFirstSeen) as String?;
      if (firstSeen == null || firstSeen.isEmpty) {
        firstSeen = now.toIso8601String();
        await CacheHelper.saveData(key: _keyFirstSeen, value: firstSeen);
      }

      // جلب عدد العمال والمشاريع وسجلات الحضور من قاعدة البيانات المحلية SQLite
      final db = await DatabaseHandler().initializeDB();
      int employeeCount = 0;
      int projectsCount = 0;
      int attendanceCount = 0;

      try {
        final empRes = await db.rawQuery('SELECT COUNT(*) as count FROM users WHERE isDeleted = 0');
        if (empRes.isNotEmpty) {
          employeeCount = (empRes.first['count'] as int?) ?? 0;
        }
      } catch (_) {}

      try {
        final projRes = await db.rawQuery('SELECT COUNT(*) as count FROM projects');
        if (projRes.isNotEmpty) {
          projectsCount = (projRes.first['count'] as int?) ?? 0;
        }
      } catch (_) {}

      try {
        final attRes = await db.rawQuery('SELECT COUNT(*) as count FROM attendance');
        if (attRes.isNotEmpty) {
          attendanceCount = (attRes.first['count'] as int?) ?? 0;
        }
      } catch (_) {}

      // لغة التطبيق ومعلومات النسخ الاحتياطي من الكاش (0ms - instant)
      final String appLanguage = (CacheHelper.getData(key: 'app_locale') as String?) ?? 'ar';
      final String? lastBackupDate = CacheHelper.getData(key: 'last_auto_sync_time') as String?;
      final String? backupEmail = CacheHelper.getData(key: 'backup_google_email') as String?;
      final int backupCount = (CacheHelper.getData(key: 'backup_success_count') as int?) ?? 0;
      final String backupFrequency = (CacheHelper.getData(key: 'backup_frequency') as String?) ?? 'weekly';
      final bool backupWifiOnly = (CacheHelper.getData(key: 'backup_wifi_only') as bool?) ?? true;
      final String? lastBackupStatus = CacheHelper.getData(key: 'backup_last_status') as String?;
      final int? backupSizeBytes = CacheHelper.getData(key: 'backup_last_size_bytes') as int?;

      // جلب معلومات الجهاز وإصدار التطبيق
      String deviceModel = 'Unknown Device';
      String osVersion = 'Unknown';
      String appVersion = 'Unknown';
      try {
        final packageInfo = await PackageInfo.fromPlatform();
        appVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
      } catch (_) {}

      try {
        final deviceInfo = DeviceInfoPlugin();
        if (Platform.isAndroid) {
          final androidInfo = await deviceInfo.androidInfo;
          deviceModel = '${androidInfo.brand} ${androidInfo.model}'.trim();
          osVersion = 'Android ${androidInfo.version.release}';
        } else if (Platform.isIOS) {
          final iosInfo = await deviceInfo.iosInfo;
          deviceModel = iosInfo.utsname.machine;
          osVersion = 'iOS ${iosInfo.systemVersion}';
        }
      } catch (_) {}

      // التحقق من حالة الاشتراك والتجربة وتاريخ الاشتراك
      bool isSubscribed = false;
      bool isTrial = true;
      int remainingTrialDays = 0;
      String? subscriptionDate;
      String? subscriptionExpiryDate;
      String? subscriptionPlan;

      try {
        isSubscribed = await SecureStorageHelper.isUserExist();
        isTrial = await SecureStorageHelper.isTrial();
        if (isSubscribed) {
          final subDate = await SecureStorageHelper.getSubscriptionDate();
          if (subDate != null) {
            subscriptionDate = subDate.toIso8601String();
          }
          final expiryDate = await SecureStorageHelper.getSubscriptionExpiryDate();
          if (expiryDate != null) {
            subscriptionExpiryDate = expiryDate.toIso8601String();
          }
          subscriptionPlan = await SecureStorageHelper.getActiveSubscriptionId();
        } else {
          remainingTrialDays = await SecureStorageHelper.getRemainingTrialDays();
        }
      } catch (_) {}

      final userCurrency =
          CacheHelper.getData(key: 'app_user_currency_code') ?? 'EGP';
      final fcmToken = CacheHelper.getData(key: 'app_fcm_token') as String?;

      // استخراج رمز الدولة من لغة النظام (بدون أي صلاحيات أو إنترنت)
      String? countryCode =
          PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
      if (countryCode == null || countryCode.isEmpty) {
        final parts = Platform.localeName.split(RegExp(r'[_-]'));
        if (parts.length > 1 && parts[1].length == 2) {
          countryCode = parts[1].toUpperCase();
        }
      }

      // تجهيز الحزمة الإحصائية
      final payload = {
        'uuid': uuid,
        'appVersion': appVersion,
        'appLanguage': appLanguage,
        'currency': userCurrency,
        if (countryCode != null && countryCode.isNotEmpty) 'countryCode': countryCode,
        'employeeCount': employeeCount,
        'projectsCount': projectsCount,
        'attendanceCount': attendanceCount,
        'deviceModel': deviceModel,
        'osVersion': osVersion,
        'isSubscribed': isSubscribed,
        'isTrial': isTrial,
        if (!isSubscribed) 'remainingTrialDays': remainingTrialDays,
        'firstSeen': firstSeen,
        'lastSeen': now.toIso8601String(),
        if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
        if (lastBackupDate != null) 'lastBackupDate': lastBackupDate,
        if (backupEmail != null && backupEmail.isNotEmpty) 'backupEmail': backupEmail,
        'backupCount': backupCount,
        'backupFrequency': backupFrequency,
        'backupWifiOnly': backupWifiOnly,
        if (lastBackupStatus != null) 'lastBackupStatus': lastBackupStatus,
        if (backupSizeBytes != null) 'backupSizeBytes': backupSizeBytes,
        if (subscriptionDate != null) 'subscriptionDate': subscriptionDate,
        if (subscriptionExpiryDate != null) 'subscriptionExpiryDate': subscriptionExpiryDate,
        if (subscriptionPlan != null) 'subscriptionPlan': subscriptionPlan,
      };

      // إرسال البيانات إلى Firebase Realtime Database عبر PATCH
      final url = Uri.parse('$_firebaseDbUrl/devices/$uuid.json');
      final response = await http.patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode(payload),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('Telemetry synced successfully: $payload');
        await CacheHelper.saveData(key: _keyLastSync, value: now.toIso8601String());
        await InAppMessageService.syncPendingAcks();
      } else {
        debugPrint('Telemetry sync failed with code: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Silent telemetry error: $e');
    }
  }

  /// تحديث توكن الإشعارات (FCM Token) فوراً في Firebase عند استلامه أو تجديده
  static Future<void> syncFcmToken(String token) async {
    if (token.isEmpty) return;
    try {
      final uuid = getOrCreateUuid();
      final url = Uri.parse('$_firebaseDbUrl/devices/$uuid.json');
      await http.patch(
        url,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'fcmToken': token}),
      );
    } catch (e) {
      debugPrint('Error syncing FCM token: $e');
    }
  }

  /// خوارزمية توليد UUID v4 قياسي
  static String _generateUuidV4() {
    final random = Random.secure();
    final values = List<int>.generate(16, (_) => random.nextInt(256));
    values[6] = (values[6] & 0x0f) | 0x40; // RFC 4122 v4
    values[8] = (values[8] & 0x3f) | 0x80; // Variant 10
    final hex = values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
