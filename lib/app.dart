// Root application widget for NeuroNode.
// Configures the dark Material 3 theme, Flutter error handler, and routes to HomeScreen.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:logger/logger.dart';

import 'screens/home_screen.dart';

class NeuroNodeApp extends StatelessWidget {
  const NeuroNodeApp({super.key});

  @override
  Widget build(BuildContext context) {
    FlutterError.onError = (FlutterErrorDetails details) {
      if (kDebugMode) {
        FlutterError.presentError(details);
      } else {
        Logger().e(
          'Flutter error',
          error: details.exception,
          stackTrace: details.stack,
        );
      }
    };

    final baseTheme = ThemeData.dark(useMaterial3: true);
    
    return MaterialApp(
      title: 'NeuroNode',
      debugShowCheckedModeBanner: false,
      theme: baseTheme.copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF1A3C5E),
        ),
        scaffoldBackgroundColor: const Color(0xFF032E1F),
        textTheme: GoogleFonts.outfitTextTheme(baseTheme.textTheme),
      ),
      home: const HomeScreen(),
    );
  }
}
