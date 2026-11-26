import 'package:flutter/foundation.dart';

enum ThemeChoice { system, light, dark, amoled }

/// Application settings.
///
/// State management decision: plain [ChangeNotifier] + [ListenableBuilder].
/// It needs no third-party dependency and is enough for Phase 0/1. If the
/// app outgrows it, the settings API stays the same and only the wiring
/// changes. Settings are in memory only for now; persistence is Phase 1.
class AppSettings extends ChangeNotifier {
  ThemeChoice _theme = ThemeChoice.system;

  ThemeChoice get theme => _theme;

  set theme(ThemeChoice value) {
    if (value == _theme) return;
    _theme = value;
    notifyListeners();
  }
}
