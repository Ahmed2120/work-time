import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:work_time/core/utils/cache_helper.dart';

/// Reliable native exact-time daily reminder service for Employee Attendance.
/// Uses a MethodChannel (`app/attendance_alarms`) backed by Android AlarmManager
/// (with boot recovery & Doze-safe daily rescheduling) and iOS UNCalendarNotificationTrigger.
class DailyReminderService {
  static const MethodChannel _channel = MethodChannel('app/attendance_alarms');

  static const String _prefsKeyRemindersV1 = 'attendance_reminders_v1';
  static const String _legacyKeyEnabled = 'daily_reminder_enabled';
  static const String _legacyKeyHour = 'daily_reminder_hour';
  static const String _legacyKeyMinute = 'daily_reminder_minute';

  static const int _defaultReminderId = 1001;

  static bool _initialized = false;
  static bool _isRequestingPermission = false;

  static Map<String, String> _defaultLocalizedText() {
    final lang = (CacheHelper.getData(key: 'app_locale') as String?) ?? 'ar';
    if (lang == 'en') {
      return const {
        'title': 'Daily Attendance Reminder 📋',
        'body': 'Time to record today\'s worker attendance and shifts.',
      };
    }
    return const {
      'title': 'تذكير التمام اليومي 📋',
      'body': 'حان وقت تسجيل حضور وانصراف العمال لليوم.',
    };
  }

  /// Initialize reminder service and reschedule active reminders on startup.
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await _migrateLegacyIfNeeded();
      final active = await _getEnabledReminders();
      if (active.isNotEmpty) {
        await _channel.invokeMethod('rescheduleAll', {'reminders': active});
      }
    } catch (e) {
      debugPrint('Error initializing DailyReminderService: $e');
    }
  }

  /// Request notification and exact alarm permissions when user enables reminders.
  /// Gracefully falls back if exact alarm permission is denied on Android 12+.
  static Future<bool> requestPermission() async {
    if (_isRequestingPermission) return false;
    _isRequestingPermission = true;

    try {
      final notifStatus = await Permission.notification.request();
      final bool notifGranted =
          notifStatus.isGranted || notifStatus.isProvisional;

      if (Platform.isAndroid) {
        try {
          final exactStatus = await Permission.scheduleExactAlarm.status;
          if (!exactStatus.isGranted) {
            await Permission.scheduleExactAlarm.request();
          }
        } catch (e) {
          // Graceful fallback: AlarmManager will use setAndAllowWhileIdle
          debugPrint('Exact alarm permission fallback: $e');
        }
      }

      return notifGranted;
    } catch (e) {
      debugPrint('Error requesting notification permission: $e');
      return false;
    } finally {
      _isRequestingPermission = false;
    }
  }

  /// Schedule daily recurring reminder at specified [time].
  static Future<void> scheduleDailyReminder(
    TimeOfDay time, {
    int id = _defaultReminderId,
    String? title,
    String? body,
    List<int>? weekdays,
  }) async {
    try {
      final defaults = _defaultLocalizedText();
      final resolvedTitle = title ?? defaults['title']!;
      final resolvedBody = body ?? defaults['body']!;

      final config = <String, dynamic>{
        'id': id,
        'title': resolvedTitle,
        'body': resolvedBody,
        'hour': time.hour,
        'minute': time.minute,
        'enabled': true,
        if (weekdays != null) 'weekdays': weekdays,
      };

      await _saveReminderConfig(id, config);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_legacyKeyEnabled, true);
      await prefs.setInt(_legacyKeyHour, time.hour);
      await prefs.setInt(_legacyKeyMinute, time.minute);

      await _channel.invokeMethod('scheduleAlarm', {
        'id': id,
        'title': resolvedTitle,
        'body': resolvedBody,
        'hour': time.hour,
        'minute': time.minute,
      });
    } catch (e) {
      debugPrint('Error in scheduleDailyReminder: $e');
    }
  }

  /// Cancel reminder by [id] (defaults to the main daily attendance reminder).
  static Future<void> cancelReminder({int id = _defaultReminderId}) async {
    try {
      final map = await _loadRemindersMap();
      final key = id.toString();
      if (map.containsKey(key) && map[key] is Map) {
        final updated = Map<String, dynamic>.from(map[key] as Map);
        updated['enabled'] = false;
        map[key] = updated;
        await _persistRemindersMap(map);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_legacyKeyEnabled, false);

      await _channel.invokeMethod('cancelAlarm', {'id': id});
    } catch (e) {
      debugPrint('Error cancelling reminder: $e');
    }
  }

  /// Trigger an immediate native test notification.
  static Future<void> showTestNotification({
    String? title,
    String? body,
  }) async {
    try {
      final lang = (CacheHelper.getData(key: 'app_locale') as String?) ?? 'ar';
      final resolvedTitle = title ??
          (lang == 'en' ? 'Test Reminder 🔔' : 'تجربة التنبيه 🔔');
      final resolvedBody = body ??
          (lang == 'en'
              ? 'Daily attendance reminder is configured and working.'
              : 'تم ضبط التنبيه اليومي بنجاح لتسجيل حضور العمال.');

      await _channel.invokeMethod('testNotification', {
        'title': resolvedTitle,
        'body': resolvedBody,
      });
    } catch (e) {
      debugPrint('Error showing test notification: $e');
    }
  }

  /// Check if the main daily reminder is enabled.
  static Future<bool> isReminderEnabled({int id = _defaultReminderId}) async {
    try {
      await _migrateLegacyIfNeeded();
      final map = await _loadRemindersMap();
      final entry = map[id.toString()];
      if (entry is Map && entry['enabled'] is bool) {
        return entry['enabled'] as bool;
      }
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_legacyKeyEnabled) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Get saved reminder time (default 09:00 AM).
  static Future<TimeOfDay> getReminderTime({int id = _defaultReminderId}) async {
    try {
      await _migrateLegacyIfNeeded();
      final map = await _loadRemindersMap();
      final entry = map[id.toString()];
      if (entry is Map) {
        final hour = (entry['hour'] as num?)?.toInt() ?? 9;
        final minute = (entry['minute'] as num?)?.toInt() ?? 0;
        return TimeOfDay(hour: hour, minute: minute);
      }
      final prefs = await SharedPreferences.getInstance();
      final hour = prefs.getInt(_legacyKeyHour) ?? 9;
      final minute = prefs.getInt(_legacyKeyMinute) ?? 0;
      return TimeOfDay(hour: hour, minute: minute);
    } catch (_) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
  }

  // ─── Persistence Helpers ───────────────────────────────────────────────────

  static Future<Map<String, dynamic>> _loadRemindersMap() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKeyRemindersV1);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  static Future<void> _persistRemindersMap(Map<String, dynamic> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKeyRemindersV1, jsonEncode(map));
  }

  static Future<void> _saveReminderConfig(
    int id,
    Map<String, dynamic> config,
  ) async {
    final map = await _loadRemindersMap();
    map[id.toString()] = config;
    await _persistRemindersMap(map);
  }

  static Future<List<Map<String, dynamic>>> _getEnabledReminders() async {
    final map = await _loadRemindersMap();
    final List<Map<String, dynamic>> active = [];
    for (final value in map.values) {
      if (value is Map && value['enabled'] == true) {
        active.add(Map<String, dynamic>.from(value));
      }
    }
    return active;
  }

  /// One-time migration from legacy SharedPreferences keys into `attendance_reminders_v1`.
  static Future<void> _migrateLegacyIfNeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(_prefsKeyRemindersV1)) return;

    final bool legacyEnabled = prefs.getBool(_legacyKeyEnabled) ?? false;
    if (!legacyEnabled) return;

    final int hour = prefs.getInt(_legacyKeyHour) ?? 9;
    final int minute = prefs.getInt(_legacyKeyMinute) ?? 0;
    final defaults = _defaultLocalizedText();

    await _saveReminderConfig(_defaultReminderId, {
      'id': _defaultReminderId,
      'title': defaults['title'],
      'body': defaults['body'],
      'hour': hour,
      'minute': minute,
      'enabled': true,
    });
  }
}
