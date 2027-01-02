import 'dart:io';

import 'package:expense_tracker/models/app_release.dart';
import 'package:expense_tracker/utils/exceptions.dart';
import 'package:expense_tracker/viewmodels/update_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const newerRelease = AppRelease(
    tagName: 'v1.4.0',
    name: 'v1.4.0',
    body: 'New features',
    htmlUrl: 'https://example.com/release',
    apkDownloadUrl: 'https://example.com/app-release.apk',
    apkSizeBytes: 5000000,
    apkSha256: 'deadbeef',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('throttles automatic checks and bypasses throttle on manual', () async {
    var now = DateTime(2027, 1, 2, 12, 0);
    var fetchCount = 0;

    final vm = UpdateViewModel(
      getCurrentVersion: () async => '1.3.0',
      fetchLatestRelease: () async {
        fetchCount++;
        return newerRelease;
      },
      notifyUpdate: (_) async {},
      now: () => now,
      isAndroid: true,
    );

    expect(await vm.checkForUpdates(manual: false), isTrue);
    expect(fetchCount, 1);
    expect(vm.hasUpdate, isTrue);

    // Within 6h window: automatic check is skipped
    now = now.add(const Duration(hours: 2));
    expect(await vm.checkForUpdates(manual: false), isFalse);
    expect(fetchCount, 1);

    // Manual check bypasses throttle
    expect(await vm.checkForUpdates(manual: true), isTrue);
    expect(fetchCount, 2);

    // After 6h window: automatic check runs again
    now = now.add(const Duration(hours: 7));
    expect(await vm.checkForUpdates(manual: false), isTrue);
    expect(fetchCount, 3);
  });

  test('skipVersion suppresses auto prompt but allows manual check', () async {
    var now = DateTime(2027, 1, 2, 12, 0);
    final vm = UpdateViewModel(
      getCurrentVersion: () async => '1.3.0',
      fetchLatestRelease: () async => newerRelease,
      notifyUpdate: (_) async {},
      now: () => now,
      isAndroid: true,
    );

    await vm.skipVersion('v1.4.0');
    expect(await vm.checkForUpdates(manual: false), isFalse);
    expect(vm.hasUpdate, isTrue);

    // Manual check still prompts even for a skipped version
    expect(await vm.checkForUpdates(manual: true), isTrue);
  });

  test(
    'checksum failure surfaces error and does not invoke installer',
    () async {
      var installCalled = false;
      final vm = UpdateViewModel(
        getCurrentVersion: () async => '1.3.0',
        fetchLatestRelease: () async => newerRelease,
        downloadApk: (release, {required onProgress}) async {
          onProgress(0.5);
          throw const DataException('SHA-256 mismatch');
        },
        installApk: (File _) async {
          installCalled = true;
        },
        notifyUpdate: (_) async {},
        isAndroid: true,
      );

      await vm.checkForUpdates(manual: true);
      await vm.downloadAndInstall();

      expect(installCalled, isFalse);
      expect(vm.isDownloading, isFalse);
      expect(vm.errorMessage, contains('SHA-256'));
    },
  );
}
