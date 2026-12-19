import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:work_time/core/services/daily_reminder_service.dart';
import 'package:work_time/core/services/telemetry_service.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/firebase_options.dart';

/// Top-level background handler required by Firebase Cloud Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    debugPrint('FCM background init error: $e');
  }
}

/// Manages Firebase Cloud Messaging (FCM) token collection, topic subscription,
/// and foreground push notification display.
class PushNotificationService {
  static const String _keyFcmToken = 'app_fcm_token';
  static const String _broadcastTopic = 'all_users';
  static bool _initialized = false;

  static String? get cachedToken =>
      CacheHelper.getData(key: _keyFcmToken) as String?;

  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final messaging = FirebaseMessaging.instance;

      // Request permission gracefully (on Android <13 this is granted automatically)
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // Fetch and sync current FCM token
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveAndSyncToken(token);
      }

      // Listen for token rotation
      messaging.onTokenRefresh.listen((newToken) {
        if (newToken.isNotEmpty) {
          _saveAndSyncToken(newToken);
        }
      });

      // Subscribe to broadcast topic so Dashboard announcements reach via Push
      await messaging.subscribeToTopic(_broadcastTopic);

      // Display foreground notifications via native high-importance channel
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notification = message.notification;
        final title = notification?.title ?? message.data['title']?.toString();
        final body = notification?.body ?? message.data['body']?.toString();
        if (title != null && title.isNotEmpty) {
          DailyReminderService.showTestNotification(
            title: title,
            body: body ?? '',
          );
        }
      });
    } catch (e) {
      debugPrint('PushNotificationService init error: $e');
    }
  }

  static Future<void> _saveAndSyncToken(String token) async {
    final previous = cachedToken;
    await CacheHelper.saveData(key: _keyFcmToken, value: token);
    if (previous != token) {
      await TelemetryService.syncFcmToken(token);
    }
  }
}
