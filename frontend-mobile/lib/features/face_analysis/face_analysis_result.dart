import 'face_metrics.dart';

/// Dados usados só para validar a foto localmente (não vão ao backend).
class CaptureQuality {
  const CaptureQuality({
    required this.yaw,
    required this.pitch,
    required this.roll,
    this.smilingProbability,
    this.leftEyeOpenProbability,
    this.rightEyeOpenProbability,
  });

  final double yaw;   // giro esquerda/direita
  final double pitch; // inclinação cima/baixo
  final double roll;  // inclinação lateral (orelha ao ombro)
  final double? smilingProbability;
  final double? leftEyeOpenProbability;
  final double? rightEyeOpenProbability;
}

class FaceAnalysisResult {
  const FaceAnalysisResult({
    required this.metrics,
    required this.quality,
    required this.processingTime,
  });

  final FaceMetrics metrics;
  final CaptureQuality quality;
  final Duration processingTime; // útil para medir desempenho no TCC
}