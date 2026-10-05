import 'dart:math' as math;

import 'face_metrics.dart';

/// Converte pontos do contorno facial em métricas. Não depende do ML Kit.
class FaceMetricsCalculator {
  const FaceMetricsCalculator._();

  // Alturas relativas (0 = topo do oval, 1 = queixo) onde medimos testa e mandíbula.
  // São heurísticas iniciais: ajuste/valide com seus dados.
  static const double foreheadLevel = 0.20;
  static const double jawLevel = 0.80;

  static FaceMetrics? calculate({
    required List<math.Point<int>> faceOval,
    required math.Point<int> leftEye,
    required math.Point<int> rightEye,
  }) {
    if (faceOval.length < 8) return null;

    final xs = faceOval.map((p) => p.x);
    final ys = faceOval.map((p) => p.y);
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);

    final width = (maxX - minX).toDouble();
    final height = (maxY - minY).toDouble();
    final eyeDistance = leftEye.distanceTo(rightEye);
    if (width <= 0 || height <= 0 || eyeDistance <= 0) return null;

    final foreheadWidth = _widthAtY(faceOval, minY + height * foreheadLevel);
    final jawWidth = _widthAtY(faceOval, minY + height * jawLevel);
    if (foreheadWidth == null || jawWidth == null) return null;

    return FaceMetrics(
      faceWidthPx: width,
      faceHeightPx: height,
      eyeDistancePx: eyeDistance,
      heightToWidthRatio: height / width,
      foreheadToFaceWidthRatio: foreheadWidth / width,
      jawToFaceWidthRatio: jawWidth / width,
      faceWidthToEyeDistanceRatio: width / eyeDistance,
    );
  }

  /// Largura do polígono na altura [y]: interseção da reta horizontal com as arestas.
  static double? _widthAtY(List<math.Point<int>> poly, double y) {
    final xs = <double>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      if (a.y == b.y) continue;
      if (y < math.min(a.y, b.y) || y > math.max(a.y, b.y)) continue;
      final t = (y - a.y) / (b.y - a.y);
      xs.add(a.x + t * (b.x - a.x));
    }
    if (xs.length < 2) return null;
    return xs.reduce(math.max) - xs.reduce(math.min);
  }
}