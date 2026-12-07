import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// App-wide constants for NeuroNode.
// Import this file wherever named constants are needed — never use magic strings.

// Display name of the application.
const String kAppName = 'NeuroNode';


// ---------------------------------------------------------------------------
// Design System
// ---------------------------------------------------------------------------

class AppColors {
  AppColors._();

  static const bgDark = Color(0xFF032E1F);
  static const bgLight = Color(0xFF00402E);
  
  static const primaryGreen = Color(0xFF00FF9D);
  static const accentGreen = Color(0xFF00D182);
  static const cardBg = Color(0x2000FF9D);
  static const cardBorder = Color(0x4000FF9D);
  
  static const textPrimary = Colors.white;
  static const textSecondary = Colors.white70;
  static const textMuted = Colors.white38;

  static const gradientBackground = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bgLight, bgDark],
  );
}

class AppStyles {
  AppStyles._();

  static TextStyle title = GoogleFonts.outfit(
    textStyle: const TextStyle(
      fontSize: 23.43,
      fontWeight: FontWeight.w400,
      color: AppColors.textPrimary,
      letterSpacing: 0,
      height: 31.23 / 23.43,
    ),
  );

  static TextStyle tagline = GoogleFonts.outfit(
    textStyle: const TextStyle(
      fontSize: 12,
      color: AppColors.textSecondary,
      letterSpacing: 0.2,
    ),
  );

  static TextStyle timer = GoogleFonts.outfit(
    textStyle: const TextStyle(
      fontSize: 42,
      fontWeight: FontWeight.w700, // Reduced from w900 for a better balance
      color: AppColors.textPrimary,
      letterSpacing: 0,
      height: 73.74 / 42,
    ),
  );

  static TextStyle statLabel = GoogleFonts.outfit(
    textStyle: const TextStyle(
      fontSize: 10.49,
      color: Color(0x6EFFFFFF), // 43% opacity white (#FFFFFF6E)
      fontWeight: FontWeight.w500, // Matching "Medium" style
      height: 20.97 / 10.49, // Exact line height ratio
    ),
  );

  static TextStyle statValue = GoogleFonts.outfit(
    textStyle: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500, // Matching "Medium" style
      color: Color(0xE6FFFFFF), // 90% opacity white (#FFFFFFE6)
      height: 24.69 / 14, // Exact line height ratio
      leadingDistribution: TextLeadingDistribution.even,
    ),
  );
}

// How often (in seconds) the node sends a heartbeat to the API server.
const int kHeartbeatIntervalSeconds = 30;

// Timeout in seconds for all API HTTP requests.
const int kApiTimeoutSeconds = 10;

// WireGuard tunnel / interface name used by this app.
const String kWireGuardInterface = 'NueroVPN';

// Full path to the WireGuard management executable on Windows.
const String kWireGuardExePath =
    r'C:\Program Files\WireGuard\wireguard.exe';

// Full path to the wg CLI tool on Windows (key generation, peer management).
const String kWgExePath = r'C:\Program Files\WireGuard\wg.exe';

// Default SOCKS5 proxy port served by the local 3proxy instance.
const int kDefaultSocks5Port = 1080;

// Default HTTP CONNECT proxy port served by the local 3proxy instance.
const int kDefaultHttpPort = 8888;

// How many successive ports to try before falling back to port 0 (OS pick).
const int kPortScanRange = 10;

// Full path to the Tailscale CLI on Windows.
const String kTailscaleExePath =
    r'C:\Program Files\Tailscale\tailscale.exe';

// Download URL for the official Tailscale Windows installer (NSIS, supports /S).
const String kTailscaleInstallerUrl =
    'https://pkgs.tailscale.com/stable/tailscale-setup-latest.exe';
