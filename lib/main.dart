// ignore_for_file: deprecated_member_use
// Flutter 3.50 moved Material into package:material_ui, but
// ar_flutter_plugin_plus still depends on package:flutter/material.dart.
// The whole app uses package:flutter/material.dart so the AR plugin's theme,
// snack bars and overlays stay fully compatible.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/library_screen.dart';
import 'services/object_repository.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.ink,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ArObjectViewerApp());
}

/// Root of the AR Object Viewer app.
class ArObjectViewerApp extends StatelessWidget {
  const ArObjectViewerApp({super.key, this.repository});

  /// Injectable catalog source, handy for tests. Defaults to the bundled
  /// `assets/data/objects.json` catalog.
  final ObjectRepository? repository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AR Object Viewer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: LibraryScreen(repository: repository ?? ObjectRepository()),
    );
  }
}
