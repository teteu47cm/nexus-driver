import 'package:package_info_plus/package_info_plus.dart';

/// Versão real do APK instalado (pubspec → build.gradle), não texto fixo na UI.
abstract final class NexusAppInfo {
  static String version = '—';
  static String buildNumber = '—';
  static String packageName = 'com.nexus.nexus_driver';

  static Future<void> load() async {
    final info = await PackageInfo.fromPlatform();
    version = info.version;
    buildNumber = info.buildNumber;
    packageName = info.packageName;
  }

  /// Ex.: `v0.1.1 (2)`
  static String get versionLabel => 'v$version ($buildNumber)';

  static String get fullLabel => 'Nexus Driver $versionLabel';
}