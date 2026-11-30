import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:share_fountain/config/app_version.dart';

String _version(String path) {
  final line = File(path)
      .readAsLinesSync()
      .firstWhere((l) => l.startsWith('version:'));
  return line.split(RegExp(r'\s+'))[1].split('+').first;
}

void main() {
  // flutter test runs with the app/ folder as the working directory.
  test('appVersion matches app/pubspec.yaml', () {
    expect(appVersion, _version('pubspec.yaml'));
  });

  test('both packages carry the same version as the app', () {
    expect(_version('../packages/sf_core/pubspec.yaml'), appVersion);
    expect(_version('../packages/sf_net/pubspec.yaml'), appVersion);
  });

  test('CHANGELOG starts with the current version', () {
    final heading = File('../CHANGELOG.md')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('## '));
    expect(heading.substring(3).split(' ').first, appVersion);
  });

  test('README status line names the current version', () {
    final readme = File('../README.md').readAsStringSync();
    expect(readme, contains('Status: v$appVersion'));
  });
}
