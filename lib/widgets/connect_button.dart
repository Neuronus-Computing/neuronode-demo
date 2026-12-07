import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/node_provider.dart';
import '../core/constants.dart';

/// Circular premium button for the NeuroNode connection.
class ConnectButton extends StatelessWidget {
  final NodeStatus status;
  final VoidCallback? onConnect;
  final VoidCallback? onDisconnect;
  final VoidCallback? onRetry;
  final VoidCallback? onConfirmOverwrite;

  const ConnectButton({
    super.key,
    required this.status,
    this.onConnect,
    this.onDisconnect,
    this.onRetry,
    this.onConfirmOverwrite,
  });

  @override
  Widget build(BuildContext context) {
    final isConnected = status == NodeStatus.connected;

    return GestureDetector(
      onTap: _getOnPressed(),
      child: SizedBox(
        width: 329.59,
        height: 329.59,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // ── Outer Pulse Rings (Behind the button, overflows without shifting) ────
            _AnimatedPulseRing(status: status),

            // ── Outermost Glowing Rings (Connected State Only) ────────────────
            AnimatedOpacity(
              duration: const Duration(milliseconds: 600),
              opacity: isConnected ? 1.0 : 0.0,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Fourth Static Glowing Ring
                  Container(
                    width: 329.59,
                    height: 329.59,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
                    child: CustomPaint(
                      painter: _GradientRingPainter(
                        strokeWidth: 1.81,
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.32, 0.65, 0.96],
                      ),
                    ),
                  ),

                  // Third Static Glowing Ring
                  Container(
                    width: 283.08,
                    height: 283.08,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
                    child: CustomPaint(
                      painter: _GradientRingPainter(
                        strokeWidth: 1.81,
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        stops: const [0.0, 0.32, 0.65, 0.96],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            
            // ── Main White Outer Ring ──────────────────────────────────────────
            Container(
              width: 250.38,
              height: 250.38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF001C12).withOpacity(0.2), // More subtle at 20% opacity
                    offset: const Offset(0, 46.96), // Figma Y-Offset
                    blurRadius: 178.81, // Figma Blur
                    spreadRadius: 0,
                  ),
                ],
              ),
              child: Center(
                // ── Inner Deep Green Circle ────────────────────────────────────
                child: Container(
                  width: 214.2,
                  height: 214.2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF032E1F), // Figma Inner Color
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // High-Fidelity Inner Shadow (using CustomPainter for pure Figma accuracy)
                      if (isConnected)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _InnerShadowPainter(
                              shadowColor: const Color(0xFF00E291).withOpacity(0.9),
                              blurRadius: 79.47,
                              offset: const Offset(0, 7.22),
                            ),
                          ),
                        ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Ultra-thin 1px Power Icon
                          CustomPaint(
                            size: const Size(54, 54),
                            painter: _PowerIconPainter(
                              color: Colors.white.withOpacity(0.9),
                              strokeWidth: 1.0,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Status Text
                          Text(
                            _getLabel(),
                            style: GoogleFonts.outfit(
                              textStyle: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getLabel() {
    return switch (status) {
      NodeStatus.idle => 'Connect Now',
      NodeStatus.connecting => 'Connecting',
      NodeStatus.connected => 'Disconnect',
      NodeStatus.disconnecting => 'Stopping',
      NodeStatus.error => 'Retry',
      NodeStatus.interfaceConflict => 'Override',
    };
  }

  VoidCallback? _getOnPressed() {
    return switch (status) {
      NodeStatus.idle => onConnect,
      NodeStatus.connecting => null,
      NodeStatus.connected => onDisconnect,
      NodeStatus.disconnecting => null,
      NodeStatus.error => onRetry,
      NodeStatus.interfaceConflict => onConfirmOverwrite,
    };
  }
}

class _AnimatedPulseRing extends StatefulWidget {
  final NodeStatus status;

  const _AnimatedPulseRing({required this.status});

  @override
  State<_AnimatedPulseRing> createState() => _AnimatedPulseRingState();
}

class _AnimatedPulseRingState extends State<_AnimatedPulseRing>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
    _animation = Tween<double>(begin: 1.0, end: 1.5).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConnecting = widget.status == NodeStatus.connecting;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 500),
      opacity: isConnecting ? 1.0 : 0.0,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Ring 1 (Pulse during Connecting only)
          AnimatedBuilder(
            animation: _animation,
            builder: (context, child) {
              return Container(
                width: 250.38 * _animation.value,
                height: 250.38 * _animation.value,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.primaryGreen.withOpacity(
                      (1 - _controller.value).clamp(0.0, 1.0),
                    ),
                    width: 2.0,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _InnerShadowPainter extends CustomPainter {
  final Color shadowColor;
  final double blurRadius;
  final Offset offset;

  _InnerShadowPainter({
    required this.shadowColor,
    required this.blurRadius,
    required this.offset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()..addOval(rect);

    // 1. Clip the canvas to the circle so the shadow only appears inside.
    canvas.clipPath(path);

    // 2. Draw the inner shadow.
    // We do this by drawing a larger hollow shape that has a shadow bleeding in.
    final Paint shadowPaint = Paint()
      ..color = shadowColor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blurRadius / 2); // Flutter blur is sigma, approx blurRadius/2

    // Move the shadow based on the offset
    canvas.translate(offset.dx, offset.dy);

    // Create a path that is essentially the circle but "inverted"
    final Path shadowPath = Path()
      ..addRect(rect.inflate(blurRadius * 2))
      ..addOval(rect)
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(shadowPath, shadowPaint);
  }

  @override
  bool shouldRepaint(covariant _InnerShadowPainter oldDelegate) {
    return oldDelegate.shadowColor != shadowColor ||
           oldDelegate.blurRadius != blurRadius ||
           oldDelegate.offset != offset;
  }
}

class _GradientRingPainter extends CustomPainter {
  final double strokeWidth;
  final Alignment begin;
  final Alignment end;
  final List<double> stops;

  _GradientRingPainter({
    required this.strokeWidth,
    required this.begin,
    required this.end,
    required this.stops,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final Paint paint = Paint()
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..shader = LinearGradient(
        begin: begin,
        end: end,
        colors: [
          const Color(0xFF22E685).withOpacity(1.0), // Anchor
          const Color(0xFF22E685).withOpacity(0.0), // Pure fade to transparent
          const Color(0xFF22E685).withOpacity(0.0), // Pure fade to transparent
          const Color(0xFF22E685).withOpacity(1.0), // Anchor
        ],
        stops: stops,
      ).createShader(rect);

    canvas.drawOval(rect, paint);
  }

  @override
  bool shouldRepaint(covariant _GradientRingPainter oldDelegate) {
    return oldDelegate.strokeWidth != strokeWidth ||
           oldDelegate.begin != begin ||
           oldDelegate.end != end ||
           oldDelegate.stops != stops;
  }
}

/// Custom painter for the power icon to allow for precise stroke thickness.
class _PowerIconPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  _PowerIconPainter({
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final radius = size.width * 0.38;

    // Standard Power Symbol has a gap at the top.
    // We'll use a gap of ~60 degrees (pi/3 radians) centered at the top.
    // Start angle: -90 (top) + 30 (half gap) = -60 degrees.
    // Sweep angle: 360 - 60 = 300 degrees.
    
    const double pi = 3.141592653589793;
    const double gapAngle = pi / 3; // 60 degrees
    const double startAngle = -(pi / 2) + (gapAngle / 2);
    const double sweepAngle = 2 * pi - gapAngle;

    final rect = Rect.fromCircle(center: Offset(centerX, centerY), radius: radius);
    canvas.drawArc(rect, startAngle, sweepAngle, false, paint);

    // Draw the vertical line in the center of the gap.
    // Starts from center and goes halfway to the top edge.
    canvas.drawLine(
      Offset(centerX, centerY - radius * 0.2), // Start slightly above center
      Offset(centerX, centerY - radius * 1.1), // End slightly above the top edge
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerIconPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}
