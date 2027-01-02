import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_release.dart';
import '../utils/exceptions.dart';

/// Singleton service that checks GitHub Releases, downloads APK assets with
/// SHA-256 verification, and launches the Android package installer.
class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const String repository = 'shenmareparas/expense_tracker';
  static final Uri _latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/$repository/releases/latest',
  );

  Future<String> getCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return AppRelease.normalizeVersion(info.version);
  }

  Future<AppRelease?> fetchLatestRelease() async {
    try {
      final response = await http
          .get(
            _latestReleaseUri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw DataException(
          'Unable to check for updates (HTTP ${response.statusCode}).',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return AppRelease.fromGitHubJson(json);
    } on TimeoutException {
      throw const NetworkException('Update check timed out. Please try again.');
    } on SocketException {
      throw const NetworkException('No internet connection.');
    }
  }

  /// Downloads [release]'s APK to a temporary file, reports progress in
  /// `[0.0, 1.0]`, and verifies the SHA-256 digest when provided by GitHub.
  Future<File> downloadApk(
    AppRelease release, {
    required void Function(double progress) onProgress,
  }) async {
    final downloadUrl = release.apkDownloadUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw const DataException('No APK asset found for this release.');
    }

    final client = http.Client();
    File? targetFile;
    IOSink? sink;

    try {
      final request = http.Request('GET', Uri.parse(downloadUrl));
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw DataException(
          'Failed to download update (HTTP ${response.statusCode}).',
        );
      }

      final tempDir = await getTemporaryDirectory();
      final safeTag = release.tagName.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      targetFile = File('${tempDir.path}/expense_tracker_$safeTag.apk');
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      sink = targetFile.openWrite();

      final totalBytes = response.contentLength ?? release.apkSizeBytes ?? 0;
      var receivedBytes = 0;

      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      final expectedDigest = release.apkSha256;
      if (expectedDigest != null && expectedDigest.isNotEmpty) {
        final actualDigest = await sha256
            .bind(targetFile.openRead())
            .first
            .then((d) => d.toString().toLowerCase());
        if (actualDigest != expectedDigest) {
          await targetFile.delete();
          throw const DataException(
            'Downloaded update failed integrity check (SHA-256 mismatch).',
          );
        }
      }

      onProgress(1.0);
      return targetFile;
    } on TimeoutException {
      await _cleanupPartial(sink, targetFile);
      throw const NetworkException('Download timed out. Please try again.');
    } on SocketException {
      await _cleanupPartial(sink, targetFile);
      throw const NetworkException('Connection lost during download.');
    } catch (_) {
      await _cleanupPartial(sink, targetFile);
      rethrow;
    } finally {
      client.close();
    }
  }

  Future<void> _cleanupPartial(IOSink? sink, File? file) async {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> installApk(File apkFile) async {
    final result = await OpenFile.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw DataException(
        result.message.isNotEmpty
            ? result.message
            : 'Unable to open installer for the downloaded APK.',
      );
    }
  }

  Future<void> openReleasePage(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
