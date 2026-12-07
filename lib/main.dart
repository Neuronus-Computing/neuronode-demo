// Entry point for the NeuroNode Flutter Windows/Linux desktop application.
// Initialises window_manager and wraps the app in ProviderScope.
// No .env — mock fixtures under assets/mock/ back the API layer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Configure the native window before showing it.
  await windowManager.ensureInitialized();
  const windowOptions = WindowOptions(
    title: 'NeuroNode',
    size: Size(420, 580),
    minimumSize: Size(420, 580),
    center: true,
    titleBarStyle: TitleBarStyle.normal,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(const ProviderScope(child: NeuroNodeApp()));
}
