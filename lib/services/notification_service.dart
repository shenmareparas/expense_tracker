import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../app/supabase_config.dart';
import '../models/app_release.dart';

/// Background FCM handler required to be a top-level entry point.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('FCM background init skipped: $e');
  }
}

/// Singleton service managing Firebase Cloud Messaging, local foreground
/// notifications, and per-device token registration in Supabase.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String splitsChannelId = 'splits_updates';
  static const String splitsChannelName = 'Split & Settlement Updates';
  static const String splitsChannelDescription =
      'Notifications when shared expenses are added, settled, or reopened.';

  static const String updatesChannelId = 'app_updates';
  static const String updatesChannelName = 'App Updates';
  static const String updatesChannelDescription =
      'Alerts when a new version of Expense Tracker is available on GitHub.';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final StreamController<String> _tapController =
      StreamController<String>.broadcast();

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;

  bool _localInitialized = false;
  bool _firebaseReady = false;
  String? _activeToken;

  /// Emits notification kinds (`'split'`, `'update'`) when tapped.
  Stream<String> get notificationTaps => _tapController.stream;

  /// Whether Firebase initialized cleanly with platform config files present.
  bool get isFirebaseReady => _firebaseReady;

  Future<void> initialize() async {
    await _initLocalNotifications();
    await _initFirebase();
  }

  Future<void> _initLocalNotifications() async {
    if (_localInitialized || kIsWeb) return;
    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: androidSettings,
          iOS: iosSettings,
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            _tapController.add(payload);
          }
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          splitsChannelId,
          splitsChannelName,
          description: splitsChannelDescription,
          importance: Importance.high,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          updatesChannelId,
          updatesChannelName,
          description: updatesChannelDescription,
          importance: Importance.defaultImportance,
        ),
      );

      _localInitialized = true;
    } catch (e) {
      debugPrint('Local notifications init failed: $e');
    }
  }

  Future<void> _initFirebase() async {
    if (_firebaseReady || kIsWeb) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(_showForegroundPush);

      await _openedAppSub?.cancel();
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final kind = message.data['kind'] as String? ?? 'split';
        _tapController.add(kind);
      });

      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) {
        final kind = initialMessage.data['kind'] as String? ?? 'split';
        _tapController.add(kind);
      }

      _firebaseReady = true;
    } catch (e) {
      // Missing google-services.json / GoogleService-Info.plist in local dev
      // should not crash the app.
      debugPrint('Firebase messaging unavailable: $e');
      _firebaseReady = false;
    }
  }

  Future<bool> requestPermission() async {
    var granted = false;

    if (_firebaseReady) {
      try {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        granted =
            settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      } catch (e) {
        debugPrint('FCM permission request failed: $e');
      }
    }

    if (_localInitialized) {
      try {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final androidGranted = await androidPlugin
            ?.requestNotificationsPermission();
        if (androidGranted != null) {
          granted = granted || androidGranted;
        }
      } catch (e) {
        debugPrint('Android notification permission request failed: $e');
      }
    }

    return granted;
  }

  Future<void> syncDeviceToken() async {
    if (!_firebaseReady) return;
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      // Standard FCM HTTP v1 uses registration tokens; FID-based register()
      // requires opting into Firebase Installation ID delivery on native.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _upsertToken(userId: userId, token: token);
      }

      await _tokenRefreshSub?.cancel();
      // ignore: deprecated_member_use
      _tokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((
        newToken,
      ) async {
        final currentUid = SupabaseConfig.client.auth.currentUser?.id;
        if (currentUid != null && newToken.isNotEmpty) {
          await _upsertToken(userId: currentUid, token: newToken);
        }
      });
    } catch (e) {
      debugPrint('Failed to sync FCM device token: $e');
    }
  }

  Future<void> _upsertToken({
    required String userId,
    required String token,
  }) async {
    final platform = defaultTargetPlatform == TargetPlatform.iOS
        ? 'ios'
        : 'android';
    await SupabaseConfig.client.from('device_tokens').upsert({
      'user_id': userId,
      'token': token,
      'platform': platform,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'token');
    _activeToken = token;
  }

  Future<void> removeDeviceToken() async {
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    if (!_firebaseReady) return;
    try {
      // ignore: deprecated_member_use
      final token = _activeToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await SupabaseConfig.client
            .from('device_tokens')
            .delete()
            .eq('token', token);
      }
    } catch (e) {
      debugPrint('Failed to remove FCM device token: $e');
    } finally {
      _activeToken = null;
    }
  }

  Future<void> _showForegroundPush(RemoteMessage message) async {
    if (!_localInitialized) return;
    final notification = message.notification;
    if (notification == null) return;

    final kind = message.data['kind'] as String? ?? 'split';
    await _localNotifications.show(
      id: message.hashCode & 0x7FFFFFFF,
      title: notification.title,
      body: notification.body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          splitsChannelId,
          splitsChannelName,
          channelDescription: splitsChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: kind,
    );
  }

  Future<void> showUpdateNotification(AppRelease release) async {
    if (!_localInitialized) return;
    await _localNotifications.show(
      id: 9001,
      title: 'Update available: v${release.version}',
      body: 'Tap to view release notes and update Expense Tracker.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          updatesChannelId,
          updatesChannelName,
          channelDescription: updatesChannelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: 'update',
    );
  }
}
