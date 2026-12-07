import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/constants.dart';
import '../providers/node_provider.dart';
import '../widgets/connect_button.dart';
import '../widgets/stat_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(nodeProvider.notifier).initialize();
    });
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    });
  }

  @override
  Widget build(BuildContext context) {
    final nodeState = ref.watch(nodeProvider);

    return Scaffold(
      backgroundColor: AppColors.bgDark,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final h = constraints.maxHeight;
          final w = constraints.maxWidth;
          
          // Responsive Scaling factors
          final isShort = h < 650;
          final scaleFactor = (h / 850).clamp(0.5, 1.0);
          
          // Adaptive gaps - Dynamically switch between Compact and Expanded mode
          final topPadding = h * (isShort ? 0.04 : 0.06);
          final sectionGap = h * (isShort ? 0.01 : 0.04);

          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // ── Background Base Color ───────────────────────────────────────
              Positioned.fill(
                child: Container(color: AppColors.bgDark),
              ),

              // ── Decorative Arch Shape (Top-Center) ─────────────────────────
              Positioned(
                top: -180, 
                left: 0,
                right: 0,
                child: Center(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                    child: CustomPaint(
                      size: const Size(394.76, 355.86),
                      painter: _ArchPainter(
                        color: const Color(0xFF06CA69).withOpacity(0.4),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Background Globe SVG ──
              Positioned(
                bottom: (isShort ? 10 : 30) * scaleFactor, // Raised on large screens to avoid cropping
                child: Opacity(
                  opacity: 0.9,
                  child: SvgPicture.asset(
                    'assets/images/globe.svg',
                    width: 370 * scaleFactor,
                    height: 370 * scaleFactor,
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),

              // ── Responsive Connect Button ──
              Positioned(
                bottom: (isShort ? 5 : 40) * scaleFactor, // Kept centered on globe
                child: Transform.scale(
                  scale: scaleFactor,
                  child: ConnectButton(
                    status: nodeState.status,
                    onConnect: () => ref.read(nodeProvider.notifier).connect(),
                    onDisconnect: () => ref.read(nodeProvider.notifier).disconnect(),
                    onRetry: () => ref.read(nodeProvider.notifier).clearError(),
                    onConfirmOverwrite: () => ref.read(nodeProvider.notifier).connectForce(),
                  ),
                ),
              ),

              SafeArea(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: w > 500 ? (w - 450) / 2 : 24),
                  child: Column(
                    children: [
                      SizedBox(height: topPadding),

                      // ── Header (Logo & Text Horizontal) ──────────────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SvgPicture.asset(
                            'assets/images/logo.svg',
                            width: 38 * (isShort ? scaleFactor.clamp(0.65, 1.0) : 1.0),
                            height: 38 * (isShort ? scaleFactor.clamp(0.65, 1.0) : 1.0),
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                          ),
                          const SizedBox(width: 12),
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white, Color(0xFF999999)],
                            ).createShader(bounds),
                            child: Text(
                              'NeuroNode',
                              style: AppStyles.title.copyWith(
                                fontSize: 23.43 * (isShort ? scaleFactor.clamp(0.8, 1.0) : 1.0),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Monitize your internet connection', 
                        style: AppStyles.tagline.copyWith(
                          fontSize: 12 * (isShort ? scaleFactor.clamp(0.85, 1.0) : 1.0),
                        ),
                      ),
                      
                      SizedBox(height: sectionGap),

                      // ── Status Badge ──────────────────────────────────────────────
                      _StatusBadge(status: nodeState.status),
                      
                      SizedBox(height: sectionGap),

                      // ── Timer ──
                      ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0xFF999999)],
                        ).createShader(bounds),
                        child: Text(
                          _formatDuration(nodeState.sessionDuration),
                          style: AppStyles.timer.copyWith(
                            color: Colors.white,
                            fontSize: 42 * (isShort ? scaleFactor.clamp(0.75, 1.0) : 1.0),
                          ),
                        ),
                      ),
                      
                      SizedBox(height: sectionGap),
                      
                      // ── Stats Row ──
                      Row(
                        children: [
                          StatCard(
                            label: 'Speed', 
                            value: nodeState.status == NodeStatus.connected 
                                ? '↓ ${_formatSpeed(nodeState.rxSpeed ?? 0)}'
                                : '--',
                            trailing: nodeState.status == NodeStatus.connected
                                ? Text(
                                    '↑ ${_formatSpeed(nodeState.txSpeed ?? 0)}',
                                    style: AppStyles.statLabel.copyWith(
                                      color: AppColors.primaryGreen,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          StatCard(
                            label: 'Your IP', 
                            value: nodeState.status == NodeStatus.connected 
                                ? (nodeState.node?.ipAddress ?? 'Hidden') 
                                : '--',
                          ),
                          const SizedBox(width: 12),
                          StatCard(
                            label: 'IP Quality', 
                            value: nodeState.status == NodeStatus.connected ? 'Good' : '--',
                            trailing: nodeState.status == NodeStatus.connected 
                                ? Container(
                                    width: 8.89,
                                    height: 8.89,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF28FE96),
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _formatDuration(int seconds) {
    final hours = (seconds / 3600).floor().toString().padLeft(2, '0');
    final minutes = ((seconds % 3600) / 60).floor().toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$hours : $minutes : $secs';
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatSpeed(double bytesPerSecond) {
    if (bytesPerSecond < 1024) return '${bytesPerSecond.toStringAsFixed(0)} B/s';
    if (bytesPerSecond < 1024 * 1024) return '${(bytesPerSecond / 1024).toStringAsFixed(1)} KB/s';
    return '${(bytesPerSecond / (1024 * 1024)).toStringAsFixed(1)} MB/s';
  }
}

class _StatusBadge extends StatelessWidget {
  final NodeStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final isConnected = status == NodeStatus.connected;
    
    return Container(
      width: 116.0, // Increased for more padding
      height: 31.0, // Increased for more padding
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        gradient: isConnected 
          ? LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.5],
              colors: [
                const Color(0xFF24F08B).withOpacity(0.4),
                const Color(0xFF24F08B).withOpacity(0.3),
              ],
            )
          : null,
        color: isConnected ? null : const Color(0xFF002615).withOpacity(0.5),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: isConnected ? const Color(0xFF22E685) : Colors.white10,
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isConnected) ...[
            SvgPicture.asset(
              'assets/images/shield.svg',
              width: 13,
              height: 13,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            isConnected ? 'Connected' : 'Not Connected',
            style: GoogleFonts.outfit(
              textStyle: const TextStyle(
                color: Colors.white,
                fontSize: 13.0,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Painters ──────────────────────────────────────────────────────────────────

/// Draws the custom organic Arch/Boomerang vector shape for the top-center glow.
class _ArchPainter extends CustomPainter {
  final Color color;

  _ArchPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path();
    
    // Smooth Arch / Boomerang Shape (recreated from Turn 66)
    // Points for the 394.76 x 355.86 shape
    path.moveTo(size.width * 0.05, size.height * 0.85);
    
    // Outer Curve to Peak
    path.quadraticBezierTo(
      size.width * 0.1, size.height * 0.2, // Control
      size.width * 0.5, 0, // Peak
    );
    
    // Outer Curve to Right Tip
    path.quadraticBezierTo(
      size.width * 0.9, size.height * 0.2, // Control
      size.width * 0.95, size.height * 0.85, // Right Tip
    );
    
    // Rounded Right Bottom Arc
    path.quadraticBezierTo(
      size.width, size.height, // Corner control
      size.width * 0.8, size.height * 0.95, // Exit point
    );
    
    // Inner Curve (The hollow bottom part)
    path.quadraticBezierTo(
      size.width * 0.5, size.height * 0.45, // Control (Inner peak)
      size.width * 0.2, size.height * 0.95, // Inner left point
    );
    
    // Rounded Left Bottom Arc
    path.quadraticBezierTo(
      0, size.height, // Corner control
      size.width * 0.05, size.height * 0.85, // Back to start
    );
    
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
