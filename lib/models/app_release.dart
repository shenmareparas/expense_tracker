/// Pure Dart model representing a GitHub Release for in-app update checks.
class AppRelease {
  final String tagName;
  final String name;
  final String body;
  final String htmlUrl;
  final DateTime? publishedAt;
  final bool isPrerelease;
  final String? apkDownloadUrl;
  final int? apkSizeBytes;
  final String? apkSha256;

  const AppRelease({
    required this.tagName,
    required this.name,
    required this.body,
    required this.htmlUrl,
    this.publishedAt,
    this.isPrerelease = false,
    this.apkDownloadUrl,
    this.apkSizeBytes,
    this.apkSha256,
  });

  /// Normalized semantic version string without a leading `v` or `+build`.
  String get version => normalizeVersion(tagName);

  /// Human-readable size for the APK asset, or null if unavailable.
  String? get formattedApkSize {
    final bytes = apkSizeBytes;
    if (bytes == null || bytes <= 0) return null;
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Parses a GitHub Releases API JSON payload (`/releases/latest`).
  factory AppRelease.fromGitHubJson(Map<String, dynamic> json) {
    final assets = (json['assets'] as List<dynamic>?) ?? const [];
    Map<String, dynamic>? apkAsset;

    for (final raw in assets) {
      if (raw is! Map<String, dynamic>) continue;
      final name = (raw['name'] as String? ?? '').toLowerCase();
      final contentType = (raw['content_type'] as String? ?? '').toLowerCase();
      if (name.endsWith('.apk') ||
          contentType == 'application/vnd.android.package-archive') {
        apkAsset = raw;
        if (name == 'app-release.apk') break;
      }
    }

    String? sha256Digest;
    final rawDigest = apkAsset?['digest'] as String?;
    if (rawDigest != null && rawDigest.isNotEmpty) {
      sha256Digest = rawDigest.toLowerCase().startsWith('sha256:')
          ? rawDigest.substring('sha256:'.length).trim().toLowerCase()
          : rawDigest.trim().toLowerCase();
    }

    final publishedRaw = json['published_at'] as String?;
    final tagName = (json['tag_name'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();

    return AppRelease(
      tagName: tagName,
      name: name.isEmpty ? tagName : name,
      body: (json['body'] as String? ?? '').trim(),
      htmlUrl: (json['html_url'] as String? ?? '').trim(),
      publishedAt: publishedRaw != null
          ? DateTime.tryParse(publishedRaw)
          : null,
      isPrerelease: (json['prerelease'] as bool?) ?? false,
      apkDownloadUrl: apkAsset?['browser_download_url'] as String?,
      apkSizeBytes: (apkAsset?['size'] as num?)?.toInt(),
      apkSha256: sha256Digest,
    );
  }

  /// Returns true when this release's semantic version is strictly greater than
  /// [currentVersion]. Ignores leading `v`/`V`, `+build` metadata, and
  /// prerelease suffixes when comparing numeric segments.
  bool isNewerThan(String currentVersion) {
    final latestParts = _parseSegments(tagName);
    final currentParts = _parseSegments(currentVersion);
    if (latestParts == null || currentParts == null) return false;

    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;
    for (var i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l != c) return l > c;
    }
    return false;
  }

  /// Strips leading `v`/`V` and trailing `+build` metadata.
  static String normalizeVersion(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
      trimmed = trimmed.substring(1);
    }
    final plusIndex = trimmed.indexOf('+');
    if (plusIndex != -1) {
      trimmed = trimmed.substring(0, plusIndex);
    }
    return trimmed.trim();
  }

  static List<int>? _parseSegments(String raw) {
    var cleaned = normalizeVersion(raw);
    final dashIndex = cleaned.indexOf('-');
    if (dashIndex != -1) {
      cleaned = cleaned.substring(0, dashIndex);
    }
    if (cleaned.isEmpty) return null;

    final parts = cleaned.split('.');
    final numbers = <int>[];
    for (final part in parts) {
      final parsed = int.tryParse(part);
      if (parsed == null || parsed < 0) return null;
      numbers.add(parsed);
    }
    return numbers;
  }
}
