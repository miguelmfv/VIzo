/// Métricas geométricas do rosto. Razões são independentes de escala
/// (distância da câmera), por isso são elas que vão ao backend.
/// Valores em pixels ficam só para depuração.
class FaceMetrics {
  const FaceMetrics({
    required this.faceWidthPx,
    required this.faceHeightPx,
    required this.eyeDistancePx,
    required this.heightToWidthRatio,
    required this.foreheadToFaceWidthRatio,
    required this.jawToFaceWidthRatio,
    required this.faceWidthToEyeDistanceRatio,
  });

  final double faceWidthPx;
  final double faceHeightPx;
  final double eyeDistancePx;
  final double heightToWidthRatio;
  final double foreheadToFaceWidthRatio;
  final double jawToFaceWidthRatio;
  final double faceWidthToEyeDistanceRatio;

  /// Contrato PROVISÓRIO com a API Django: ajuste os nomes quando definir os endpoints.
  Map<String, dynamic> toJson() => {
    'schema_version': 1,
    'height_to_width_ratio': _r(heightToWidthRatio),
    'forehead_to_face_width_ratio': _r(foreheadToFaceWidthRatio),
    'jaw_to_face_width_ratio': _r(jawToFaceWidthRatio),
    'face_width_to_eye_distance_ratio': _r(faceWidthToEyeDistanceRatio),
  };

  static double _r(double v) => double.parse(v.toStringAsFixed(4));

  @override
  String toString() =>
      'FaceMetrics(w=${faceWidthPx.toStringAsFixed(0)}px, h=${faceHeightPx.toStringAsFixed(0)}px, '
          'h/w=${heightToWidthRatio.toStringAsFixed(3)}, '
          'forehead=${foreheadToFaceWidthRatio.toStringAsFixed(3)}, '
          'jaw=${jawToFaceWidthRatio.toStringAsFixed(3)}, '
          'w/eyes=${faceWidthToEyeDistanceRatio.toStringAsFixed(3)})';
}