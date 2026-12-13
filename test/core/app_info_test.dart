import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:drink_water_app/core/app_info.dart';

void main() {
  test('AppInfo version and build match pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);

    expect(match, isNotNull, reason: 'pubspec.yaml 必须包含 version: x.y.z+n');
    expect(AppInfo.version, match!.group(1));
    expect(AppInfo.build, match.group(2));
  });
}
