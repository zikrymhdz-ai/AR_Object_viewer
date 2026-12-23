// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Animated scan guide shown over the camera until an object is placed.
///
/// Four corner brackets frame a small pulsing mint target, suggesting where to
/// tap to place the object. The animation runs at a gentle 1.8 second cycle and
/// is mounted only while nothing has been placed.
class ScanReticle extends StatefulWidget {
  const ScanReticle({super.key, this.size = 92, this.active = true});

  final double size;

  /// When false the pulse stops (used while an anchor is being created).
  final bool active;

  @override
  State<ScanReticle> createState() => _ScanReticleState();
}

class _ScanReticleState extends State<ScanReticle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ScanReticle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _ScanReticlePainter(progress: _controller.value),
          ),
        ),
      ),
    );
  }
}

class _ScanReticlePainter extends CustomPainter {
  _ScanReticlePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final shortest = math.min(size.width, size.height);

    // Four rounded corner brackets.
    final bracketPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const inset = 5.0;
    const length = 17.0;
    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    const radius = 10.0;

    final brackets = Path()
      // Top-left
      ..moveTo(left, top + length)
      ..lineTo(left, top + radius)
      ..quadraticBezierTo(left, top, left + radius, top)
      ..lineTo(left + length, top)
      // Top-right
      ..moveTo(right - length, top)
      ..lineTo(right - radius, top)
      ..quadraticBezierTo(right, top, right, top + radius)
      ..lineTo(right, top + length)
      // Bottom-right
      ..moveTo(right, bottom - length)
      ..lineTo(right, bottom - radius)
      ..quadraticBezierTo(right, bottom, right - radius, bottom)
      ..lineTo(right - length, bottom)
      // Bottom-left
      ..moveTo(left + length, bottom)
      ..lineTo(left + radius, bottom)
      ..quadraticBezierTo(left, bottom, left, bottom - radius)
      ..lineTo(left, bottom - length);

    canvas.drawPath(brackets, bracketPaint);

    // Soft mint halo behind the target.
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.mint.withValues(alpha: 0.24),
          AppColors.mint.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: shortest * 0.28));
    canvas.drawCircle(center, shortest * 0.28, haloPaint);

    // Expanding pulse ring.
    final pulseRadius = shortest * (0.08 + 0.16 * progress);
    final pulsePaint = Paint()
      ..color = AppColors.mint.withValues(alpha: (1 - progress) * 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, pulseRadius, pulsePaint);

    // Fixed inner ring and centre dot.
    final ringPaint = Paint()
      ..color = AppColors.mint.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, shortest * 0.085, ringPaint);

    canvas.drawCircle(
      center,
      shortest * 0.032,
      Paint()..color = AppColors.mint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanReticlePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
