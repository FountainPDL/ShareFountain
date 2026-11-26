import 'package:flutter/foundation.dart';
import 'package:sf_core/sf_core.dart';

/// Detects the platform the app is running on (works on web too).
SfPlatform detectPlatform() {
  if (kIsWeb) return SfPlatform.web;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return SfPlatform.android;
    case TargetPlatform.iOS:
      return SfPlatform.ios;
    case TargetPlatform.windows:
      return SfPlatform.windows;
    case TargetPlatform.macOS:
      return SfPlatform.macos;
    case TargetPlatform.linux:
      return SfPlatform.linux;
    case TargetPlatform.fuchsia:
      return SfPlatform.unknown;
  }
}

/// Capability registry for the current platform.
///
/// Phase 0 only knows what each platform could support in principle.
/// Runtime probing (permissions, OS version, network state) arrives with the
/// platform adapters in later phases.
CapabilityRegistry detectCapabilities() =>
    CapabilityRegistry.forPlatform(detectPlatform());

String platformLabel(SfPlatform platform) {
  switch (platform) {
    case SfPlatform.android:
      return 'Android';
    case SfPlatform.ios:
      return 'iOS / iPadOS';
    case SfPlatform.windows:
      return 'Windows';
    case SfPlatform.macos:
      return 'macOS';
    case SfPlatform.linux:
      return 'Linux';
    case SfPlatform.web:
      return 'Web browser';
    case SfPlatform.unknown:
      return 'Unknown platform';
  }
}
