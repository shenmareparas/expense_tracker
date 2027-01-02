import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_release.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../utils/exceptions.dart';

/// Manages GitHub Releases update checks, download progress, version skipping,
/// and APK installation handoff.
class UpdateViewModel extends ChangeNotifier {
  static const String _lastCheckKey = 'last_update_check_ms';
  static const String _skippedVersionKey = 'skipped_update_version';
  static const Duration autoCheckThrottle = Duration(hours: 6);

  final Future<String> Function() _getCurrentVersion;
  final Future<AppRelease?> Function() _fetchLatestRelease;
  final Future<File> Function(
    AppRelease release, {
    required void Function(double progress) onProgress,
  })
  _downloadApk;
  final Future<void> Function(File apkFile) _installApk;
  final Future<void> Function(String url) _openReleasePage;
  final Future<void> Function(AppRelease release)? _notifyUpdate;
  final DateTime Function() _now;
  final bool _isAndroid;

  SharedPreferences? _prefs;
  String _currentVersion = '';
  AppRelease? _latestRelease;
  String? _skippedVersion;
  bool _hasUpdate = false;
  bool _isChecking = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _errorMessage;

  UpdateViewModel({
    Future<String> Function()? getCurrentVersion,
    Future<AppRelease?> Function()? fetchLatestRelease,
    Future<File> Function(
      AppRelease release, {
      required void Function(double progress) onProgress,
    })?
    downloadApk,
    Future<void> Function(File apkFile)? installApk,
    Future<void> Function(String url)? openReleasePage,
    Future<void> Function(AppRelease release)? notifyUpdate,
    DateTime Function()? now,
    bool? isAndroid,
  }) : _getCurrentVersion =
           getCurrentVersion ?? UpdateService.instance.getCurrentVersion,
       _fetchLatestRelease =
           fetchLatestRelease ?? UpdateService.instance.fetchLatestRelease,
       _downloadApk = downloadApk ?? UpdateService.instance.downloadApk,
       _installApk = installApk ?? UpdateService.instance.installApk,
       _openReleasePage =
           openReleasePage ?? UpdateService.instance.openReleasePage,
       _notifyUpdate =
           notifyUpdate ?? NotificationService.instance.showUpdateNotification,
       _now = now ?? DateTime.now,
       _isAndroid = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  String get currentVersion => _currentVersion;
  AppRelease? get latestRelease => _latestRelease;
  String? get skippedVersion => _skippedVersion;
  bool get hasUpdate => _hasUpdate;
  bool get isChecking => _isChecking;
  bool get isDownloading => _isDownloading;
  double get downloadProgress => _downloadProgress;
  String? get errorMessage => _errorMessage;
  bool get isAndroid => _isAndroid;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<void> loadVersionInfo() async {
    try {
      final prefs = await _getPrefs();
      _skippedVersion = prefs.getString(_skippedVersionKey);
      _currentVersion = await _getCurrentVersion();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load version info: $e');
    }
  }

  /// Checks GitHub Releases for a newer version.
  ///
  /// When [manual] is `false`, respects [autoCheckThrottle] and suppresses
  /// prompting if the latest release matches [_skippedVersion].
  /// Returns `true` when the UI should prompt the user about an update.
  Future<bool> checkForUpdates({bool manual = false}) async {
    if (_isChecking || _isDownloading) return false;

    final prefs = await _getPrefs();
    _skippedVersion = prefs.getString(_skippedVersionKey);

    if (_currentVersion.isEmpty) {
      try {
        _currentVersion = await _getCurrentVersion();
      } catch (e) {
        debugPrint('Failed to read current version: $e');
      }
    }

    if (!manual) {
      final lastCheckMs = prefs.getInt(_lastCheckKey);
      if (lastCheckMs != null) {
        final elapsed = _now().difference(
          DateTime.fromMillisecondsSinceEpoch(lastCheckMs),
        );
        if (elapsed < autoCheckThrottle) {
          return false;
        }
      }
    }

    _isChecking = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final release = await _fetchLatestRelease();
      await prefs.setInt(_lastCheckKey, _now().millisecondsSinceEpoch);

      _latestRelease = release;
      _hasUpdate =
          release != null &&
          _currentVersion.isNotEmpty &&
          release.isNewerThan(_currentVersion);

      if (!_hasUpdate || release == null) return false;

      if (!manual && _skippedVersion == release.version) {
        return false;
      }

      if (!manual && _notifyUpdate != null) {
        try {
          await _notifyUpdate(release);
        } catch (e) {
          debugPrint('Failed to display update notification: $e');
        }
      }

      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Failed to check for updates. Please try again.';
      return false;
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<void> skipVersion(String version) async {
    final normalized = AppRelease.normalizeVersion(version);
    _skippedVersion = normalized;
    final prefs = await _getPrefs();
    await prefs.setString(_skippedVersionKey, normalized);
    notifyListeners();
  }

  Future<void> downloadAndInstall() async {
    final release = _latestRelease;
    if (release == null || _isDownloading) return;

    if (!_isAndroid) {
      await _openReleasePage(release.htmlUrl);
      return;
    }

    _isDownloading = true;
    _downloadProgress = 0.0;
    _errorMessage = null;
    notifyListeners();

    try {
      final apkFile = await _downloadApk(
        release,
        onProgress: (progress) {
          _downloadProgress = progress;
          notifyListeners();
        },
      );
      await _installApk(apkFile);
    } on AppException catch (e) {
      _errorMessage = e.message;
    } catch (_) {
      _errorMessage = 'Failed to install update. Please try again.';
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  Future<void> openReleasePage() async {
    final url = _latestRelease?.htmlUrl;
    if (url != null && url.isNotEmpty) {
      await _openReleasePage(url);
    }
  }
}
