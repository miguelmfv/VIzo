import 'package:flutter/material.dart' ;
import 'dart:math' as math;

/// FaceGuideOverlay — Overlay visual de guia de posicionamento facial
///
/// Exibe:
/// - Oval tracejado animado (pulsante) no centro
/// - Corner brackets nos 4 cantos da área da câmera
///
/// Futuramente: substituir o oval estático pelo face mesh
/// retornado pelo ML Kit (google_ml_kit).
class FaceGuideOverlay extends StatefulWidget {
  const FaceGuideOverlay({super.key});

  @override
  State<FaceGuideOverlay> createState() => _FaceGuideOverlayState();
}

class _FaceGuideOverlayState extends State<FaceGuideOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.3, end: 0.8).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Corner brackets ───────────────────
        ..._buildCornerBrackets(),

        // ── Oval guia de rosto ────────────────
        Center(
          child: AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, _) {
              return CustomPaint(
                size: const Size(230, 310),
                painter: _FaceOvalPainter(
                  opacity: _pulseAnimation.value,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _buildCornerBrackets() {
    const size = 24.0;
    const thickness = 2.0;
    const color = Colors.white54;
    const padding = 16.0;

    return [
      // Top-left
      const Positioned(
        top: padding, left: padding,
        child: _CornerBracket(
          size: size, thickness: thickness, color: color,
          rotation: 0,
        ),
      ),
      // Top-right
      const Positioned(
        top: padding, right: padding,
        child: _CornerBracket(
          size: size, thickness: thickness, color: color,
          rotation: math.pi / 2,
        ),
      ),
      // Bottom-left
      const Positioned(
        bottom: padding, left: padding,
        child: _CornerBracket(
          size: size, thickness: thickness, color: color,
          rotation: -math.pi / 2,
        ),
      ),
      // Bottom-right
      const Positioned(
        bottom: padding, right: padding,
        child: _CornerBracket(
          size: size, thickness: thickness, color: color,
          rotation: math.pi,
        ),
      ),
    ];
  }
}

// ─── Painter: oval tracejado ─────────────────────────────
class _FaceOvalPainter extends CustomPainter {
  final double opacity;

  _FaceOvalPainter({required this.opacity});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    // Dash path para oval tracejado
    final path = Path()
      ..addOval(Rect.fromLTWH(0, 0, size.width, size.height));

    _drawDashedPath(canvas, path, paint);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    const dashLength = 12.0;
    const gapLength = 6.0;

    final pathMetrics = path.computeMetrics();
    for (final metric in pathMetrics) {
      double distance = 0;
      while (distance < metric.length) {
        final start = distance;
        num end = (distance + dashLength).clamp(0, metric.length);
        canvas.drawPath(metric.extractPath(start, end.toDouble()), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(_FaceOvalPainter oldDelegate) =>
      oldDelegate.opacity != opacity;
}

// ─── Widget: corner bracket ──────────────────────────────
class _CornerBracket extends StatelessWidget {
  final double size;
  final double thickness;
  final Color color;
  final double rotation;

  const _CornerBracket({
    required this.size,
    required this.thickness,
    required this.color,
    required this.rotation,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotation,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _BracketPainter(thickness, color)),
      ),
    );
  }
}

class _BracketPainter extends CustomPainter {
  final double thickness;
  final Color color;

  _BracketPainter(this.thickness, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Linha horizontal (topo)
    canvas.drawLine(Offset.zero, Offset(size.width, 0), paint);
    // Linha vertical (esquerda)
    canvas.drawLine(Offset.zero, Offset(0, size.height), paint);
  }

  @override
  bool shouldRepaint(_BracketPainter old) => false;
}