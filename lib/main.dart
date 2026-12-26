import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'pages/main_shell.dart';
import 'services/theme_mode_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final themeController = ThemeModeController();
  await themeController.load();
  runApp(ResthouseApp(themeController: themeController));
}

class ResthouseApp extends StatefulWidget {
  const ResthouseApp({super.key, this.themeController});

  final ThemeModeController? themeController;

  @override
  State<ResthouseApp> createState() => _ResthouseAppState();
}

class _ResthouseAppState extends State<ResthouseApp> {
  late final ThemeModeController _themeController;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.themeController == null;
    _themeController = widget.themeController ?? ThemeModeController();
    if (_ownsController) {
      _themeController.load();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _themeController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      controller: _themeController,
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'إدارة الاستراحة',
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: _themeController.mode,
            builder: (context, child) {
              final overlay = AppPalette.of(context).overlayStyle;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlay,
                child: child ?? const SizedBox.shrink(),
              );
            },
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ar', 'SA')],
            locale: const Locale('ar', 'SA'),
            home: const MainShellPage(),
          );
        },
      ),
    );
  }
}
