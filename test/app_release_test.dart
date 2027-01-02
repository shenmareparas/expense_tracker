import 'package:expense_tracker/models/app_release.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppRelease.isNewerThan', () {
    test('compares semantic versions with optional v prefix and build', () {
      const r131 = AppRelease(
        tagName: 'v1.3.1',
        name: 'v1.3.1',
        body: 'Bug fixes',
        htmlUrl: 'https://github.com/shenmareparas/expense_tracker/releases',
      );
      expect(r131.isNewerThan('1.3.0'), isTrue);
      expect(r131.isNewerThan('1.3.0+7'), isTrue);
      expect(r131.isNewerThan('v1.3.1'), isFalse);
      expect(r131.isNewerThan('1.3.1+9'), isFalse);
      expect(r131.isNewerThan('1.4.0'), isFalse);
      expect(r131.isNewerThan('2.0.0'), isFalse);
    });

    test('handles differing segment lengths and malformed tags', () {
      const r14 = AppRelease(
        tagName: 'v1.4',
        name: 'v1.4',
        body: '',
        htmlUrl: 'https://example.com',
      );
      expect(r14.isNewerThan('1.3.9'), isTrue);
      expect(r14.isNewerThan('1.4.0'), isFalse);

      const invalid = AppRelease(
        tagName: 'nightly',
        name: 'nightly',
        body: '',
        htmlUrl: 'https://example.com',
      );
      expect(invalid.isNewerThan('1.3.0'), isFalse);
    });
  });

  group('AppRelease.fromGitHubJson', () {
    test('extracts app-release.apk URL, size, and sha256 digest', () {
      final release = AppRelease.fromGitHubJson({
        'tag_name': 'v1.4.0',
        'name': 'Version 1.4.0',
        'body': '- Push notifications\n- In-app updater',
        'html_url': 'https://github.com/shenmareparas/expense_tracker/releases/tag/v1.4.0',
        'published_at': '2027-01-02T12:00:00Z',
        'prerelease': false,
        'assets': [
          {
            'name': 'notes.txt',
            'content_type': 'text/plain',
            'size': 120,
            'browser_download_url': 'https://example.com/notes.txt',
          },
          {
            'name': 'app-release.apk',
            'content_type': 'application/vnd.android.package-archive',
            'size': 10485760,
            'digest': 'sha256:ABCDEF123456',
            'browser_download_url': 'https://example.com/app-release.apk',
          },
        ],
      });

      expect(release.version, '1.4.0');
      expect(release.apkDownloadUrl, 'https://example.com/app-release.apk');
      expect(release.apkSizeBytes, 10485760);
      expect(release.formattedApkSize, '10.0 MB');
      expect(release.apkSha256, 'abcdef123456');
      expect(release.isPrerelease, isFalse);
    });
  });
}
