// lib/features/measurement_detail/widgets/face_landmarks_sketch.dart
//
// Hoje desenha um placeholder (oval + pontos de exemplo), igual ao mockup.
// Quando os landmarks reais do ML Kit estiverem disponíveis na tela,
// basta passar `landmarks` preenchido que o desenho real entra no lugar.

import 'dart:math';
import 'package:flutter/material.dart';
import '../../../data/models/measurement_detail.dart';
import '../../../shared/themes/app_theme.dart';

class FaceLandmarksSketch extends StatelessWidget {
  final List<FaceLandmarkPoint> landmarks;

  const FaceLandmarksSketch({super.key, this.landmarks = const []});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _FaceSketchPainter(landmarks: landmarks),
        child: Container(),
      ),
    );
  }
}

class _FaceSketchPainter extends CustomPainter {
  final List<FaceLandmarkPoint> landmarks;

  _FaceSketchPainter({required this.landmarks});

  @override
  void paint(Canvas canvas, Size size) {
    final outlinePaint = Paint()
      ..color = AppColors.textPrimary.withOpacity(0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    final dotPaint = Paint()..color = AppColors.error;

    if (landmarks.isEmpty) {
      _paintPlaceholder(canvas, size, outlinePaint, dotPaint);
      return;
    }

    for (final point in landmarks) {
      final offset = Offset(point.x * size.width, point.y * size.height);
      canvas.drawCircle(offset, 3, dotPaint);
    }
  }

  void _paintPlaceholder(
      Canvas canvas, Size size, Paint outlinePaint, Paint dotPaint) {
    final center = Offset(size.width / 2, size.height * 0.4);
    final faceRadiusX = size.width * 0.26;
    final faceRadiusY = size.height * 0.3;
    final faceOval = Rect.fromCenter(
      center: center,
      width: faceRadiusX * 2,
      height: faceRadiusY * 2,
    );

    // Contorno do rosto.
    canvas.drawOval(faceOval, outlinePaint);

    // Pontos pontilhados ao redor do contorno (feito só pra parecer com um
    // mapa de landmarks real).
    const pointCount = 20;
    for (int i = 0; i < pointCount; i++) {
      final angle = (2 * pi * i) / pointCount;
      final dx = center.dx + faceRadiusX * cos(angle);
      final dy = center.dy + faceRadiusY * sin(angle);
      canvas.drawCircle(Offset(dx, dy), 2.4, dotPaint);
    }

    // Silhueta de ombros, só pra dar contexto visual (como no mockup).
    final shouldersPath = Path()
      ..moveTo(size.width * 0.22, size.height * 0.92)
      ..lineTo(size.width * 0.28, size.height * 0.62)
      ..lineTo(size.width * 0.72, size.height * 0.62)
      ..lineTo(size.width * 0.78, size.height * 0.92);
    canvas.drawPath(shouldersPath, outlinePaint);
  }

  @override
  bool shouldRepaint(covariant _FaceSketchPainter oldDelegate) {
    return oldDelegate.landmarks != landmarks;
  }
}