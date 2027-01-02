import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart';

/// Manages user notification preferences, OS permission state, and FCM token
/// registration lifecycle for the signed-in user.
class NotificationViewModel extends ChangeNotifier {
  final NotificationService _notificationService;
  final AuthService _authService;

  SharedPreferences? _prefs;
  bool _enabled = true;
  bool _permissionGranted = false;
  bool _isBusy = false;
  String? _initializedForUserId;

  NotificationViewModel({
    NotificationService? notificationService,
    AuthService? authService,
  }) : _notificationService =
           notificationService ?? NotificationService.instance,
       _authService = authService ?? AuthService.instance;

  bool get enabled => _enabled;
  bool get permissionGranted => _permissionGranted;
  bool get isBusy => _isBusy;
  bool get isFirebaseReady => _notificationService.isFirebaseReady;

  /// Broadcast stream of tapped notification kinds (`'split'`, `'update'`).
  Stream<String> get notificationTaps => _notificationService.notificationTaps;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  String _prefsKey(String uid) => 'notifications_enabled_$uid';

  Future<void> initializeForUser() async {
    final uid = _authService.currentUser?.id;
    if (uid == null || _initializedForUserId == uid) return;

    _isBusy = true;
    notifyListeners();

    try {
      final prefs = await _getPrefs();
      _enabled = prefs.getBool(_prefsKey(uid)) ?? true;
      _initializedForUserId = uid;

      if (_enabled) {
        _permissionGranted = await _notificationService.requestPermission();
        if (_permissionGranted) {
          await _notificationService.syncDeviceToken();
        }
      }
    } catch (e) {
      debugPrint('NotificationViewModel init failed: $e');
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> setEnabled(bool value) async {
    final uid = _authService.currentUser?.id;
    _isBusy = true;
    notifyListeners();

    try {
      _enabled = value;
      if (uid != null) {
        final prefs = await _getPrefs();
        await prefs.setBool(_prefsKey(uid), value);
      }

      if (value) {
        _permissionGranted = await _notificationService.requestPermission();
        if (_permissionGranted) {
          await _notificationService.syncDeviceToken();
        }
      } else {
        await _notificationService.removeDeviceToken();
      }
    } catch (e) {
      debugPrint('Failed to update notification setting: $e');
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> reset() async {
    _initializedForUserId = null;
    try {
      await _notificationService.removeDeviceToken();
    } catch (e) {
      debugPrint('Failed to remove token during reset: $e');
    }
    _enabled = true;
    _permissionGranted = false;
    notifyListeners();
  }
}
