/// The app version shown in the UI.
///
/// Single source for UI text. Must equal the version in app/pubspec.yaml;
/// `scripts/bump-version.sh` updates both and `scripts/ci/check-version.sh`
/// (and test/version_test.dart) fail if they ever differ.
const String appVersion = '0.4.1';
