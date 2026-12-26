import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Device appearance preference. Stored as a small JSON file, never in SQLite
/// and never included in operational backups.
class ThemeModeController extends ChangeNotifier {
  ThemeModeController({
    ThemeMode initialMode = ThemeMode.system,
    Future<Directory> Function()? supportDirectory,
  }) : _mode = initialMode,
       _supportDirectory = supportDirectory;

  static const fileName = 'theme_mode.json';

  final Future<Directory> Function()? _supportDirectory;
  ThemeMode _mode;
  ThemeMode get mode => _mode;

  Future<File> _preferenceFile() async {
    final supportDirectory = _supportDirectory;
    final directory = supportDirectory != null
        ? await supportDirectory()
        : await getApplicationSupportDirectory();
    return File(p.join(directory.path, fileName));
  }

  Future<void> load() async {
    try {
      final file = await _preferenceFile();
      if (!await file.exists()) {
        _mode = ThemeMode.system;
        notifyListeners();
        return;
      }
      final decoded = jsonDecode(await file.readAsString());
      final raw = decoded is Map ? decoded['themeMode']?.toString() : null;
      _mode = switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      _mode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final file = await _preferenceFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode(<String, String>{'themeMode': mode.name}),
        flush: true,
      );
    } catch (_) {
      // Keep the in-memory choice even if persistence fails.
    }
  }
}

class ThemeModeScope extends InheritedNotifier<ThemeModeController> {
  const ThemeModeScope({
    super.key,
    required ThemeModeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeModeController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ThemeModeScope>()
        ?.notifier;
  }

  static ThemeModeController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'ThemeModeScope is missing above this context.');
    return controller!;
  }
}
