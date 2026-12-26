import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:resthouse_app/services/theme_mode_controller.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('resthouse_theme_');
  });

  tearDown(() async {
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  ThemeModeController controller() {
    return ThemeModeController(supportDirectory: () async => directory);
  }

  test('theme controller defaults to system', () async {
    final theme = controller();
    expect(theme.mode, ThemeMode.system);
    await theme.load();
    expect(theme.mode, ThemeMode.system);
    theme.dispose();
  });

  test('theme controller persists a change', () async {
    final theme = controller();
    await theme.load();
    expect(theme.mode, ThemeMode.system);

    await theme.setMode(ThemeMode.dark);
    expect(theme.mode, ThemeMode.dark);

    final stored = File(path.join(directory.path, ThemeModeController.fileName));
    expect(stored.existsSync(), isTrue);
    expect(stored.readAsStringSync(), contains('dark'));

    final restored = controller();
    await restored.load();
    expect(restored.mode, ThemeMode.dark);

    theme.dispose();
    restored.dispose();
  });
}
