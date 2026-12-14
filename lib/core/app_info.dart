import 'dart:io';

/// App-level build metadata used in user-facing diagnostics.
///
/// Flutter has no built-in package-info reader, and this project does not add
/// dependencies. Keep [version] and [build] in sync with `pubspec.yaml`; a test
/// reads the pubspec so the two cannot silently drift.
class AppInfo {
  AppInfo._();

  static const String version = '1.3.1';
  static const String build = '14';

  static String get fullVersion => '$version+$build';

  static String get platform {
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return Platform.operatingSystem;
  }
}
