import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show decodeImageFromList;

import 'package:face_app/features/face_analysis/face_geometry.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import 'face_analysis_exception.dart';
import 'face_analysis_result.dart';
import 'face_metrics_calculator.dart';

class FaceDetectionService {
  FaceDetectionService({FaceDetector? detector})
      : _detector = detector ??
      FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate, // foto estática: priorize precisão
          enableContours: true,       // oval do rosto (36 pontos) -> métricas
          enableLandmarks: true,      // olhos, nariz, boca, orelhas
          enableClassification: true, // sorriso / olhos abertos
          minFaceSize: 0.50,          // ignora rostos com largura < 50% da largura da imagem
                                      // (0.50 = 50%; o valor fica, D-24 — só o comentário estava errado)
          enableTracking: true,
        ),
      );

  final FaceDetector _detector;

  // Limites de pose (graus). Ajuste conforme os testes.
  static const double maxYaw = 15;
  static const double maxPitch = 15;
  static const double maxRoll = 15;

  static const _logName = 'FaceAnalysis';

  Future<FaceAnalysisResult> analyze(String imagePath) async {
    final stopwatch = Stopwatch()..start();
    _log('Analisando: $imagePath');

    final List<Face> faces;
    try {
      // InputImage.fromFilePath lê o arquivo e respeita a orientação EXIF.
      faces = await _detector.processImage(InputImage.fromFilePath(imagePath));
    } catch (e) {
      _log('Erro no detector: $e');
      throw FaceAnalysisException(FaceAnalysisFailure.detectorError, cause: e);
    }

    if (faces.isEmpty) {
      _log('Nenhum rosto detectado');
      throw const FaceAnalysisException(FaceAnalysisFailure.noFaceDetected);
    }
    
    if (faces.length > 1) {
      _log('Mais de um rosto foi detectado');
      throw const FaceAnalysisException(FaceAnalysisFailure.moreThanOneFace);
    }

    // Com contornos habilitados, o ML Kit devolve apenas o rosto mais proeminente.
    final face = faces.first;
    if (kDebugMode) _logRawFace(face);

    // [T4-INSTRUMENTACAO] temporário: medir o rosto em relação à imagem.
    // debugPrint e não _log: developer.log não chega ao logcat, só ao
    // serviço da VM. Medido no aparelho — a primeira captura não logou nada.
    if (kDebugMode) {
      final imgSize = await _readImageSize(imagePath);
      final fracao = face.boundingBox.width / imgSize.width;
      debugPrint('[T4-captura] imagem=${imgSize.width.toInt()}x${imgSize.height.toInt()}'
          ' bbox=${face.boundingBox}'
          ' bboxLargura=${face.boundingBox.width.toStringAsFixed(1)}'
          ' fracaoLargura=${fracao.toStringAsFixed(4)}');
    }

    final yaw = face.headEulerAngleY;
    final pitch = face.headEulerAngleX;
    final roll = face.headEulerAngleZ;
    final oval = face.contours[FaceContourType.face]?.points;
    final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;

    if (yaw == null || pitch == null || roll == null ||
        oval == null || leftEye == null || rightEye == null) {
      throw const FaceAnalysisException(
        FaceAnalysisFailure.incompleteData,
        details: 'Contorno, olhos ou ângulos ausentes',
      );
    }

    if (yaw.abs() > maxYaw || pitch.abs() > maxPitch || roll.abs() > maxRoll) {
      throw FaceAnalysisException(
        FaceAnalysisFailure.poorPose,
        details: 'yaw=$yaw pitch=$pitch roll=$roll',
      );
    }

    final metrics = FaceMetricsCalculator.calculate(
      faceOval: oval,
      leftEye: leftEye,
      rightEye: rightEye,
    );
    if (metrics == null) {
      throw const FaceAnalysisException(
        FaceAnalysisFailure.incompleteData,
        details: 'Falha ao calcular métricas',
      );
    }

    stopwatch.stop();
    _log('OK em ${stopwatch.elapsedMilliseconds}ms -> $metrics');

    return FaceAnalysisResult(
      metrics: metrics,
      quality: CaptureQuality(
        yaw: yaw,
        pitch: pitch,
        roll: roll,
        smilingProbability: face.smilingProbability,
        leftEyeOpenProbability: face.leftEyeOpenProbability,
        rightEyeOpenProbability: face.rightEyeOpenProbability,
      ),
      geometry: _buildGeometry(face, oval),
      imageSize: await _readImageSize(imagePath),
      processingTime: stopwatch.elapsed,
    );
  }

  /// Libera o recurso nativo. Obrigatório ao descartar o serviço.
  Future<void> dispose() => _detector.close();

  /// Despeja o que o ML Kit devolveu: útil para entender a saída bruta.
  void _logRawFace(Face face) {
    _log('boundingBox: ${face.boundingBox}');
    _log('ângulos  X(pitch)=${face.headEulerAngleX}  Y(yaw)=${face.headEulerAngleY}  Z(roll)=${face.headEulerAngleZ}');
    _log('sorriso=${face.smilingProbability}  olhoEsq=${face.leftEyeOpenProbability}  olhoDir=${face.rightEyeOpenProbability}');
    face.landmarks.forEach((type, lm) => _log('landmark ${type.name}: ${lm?.position}'));
    face.contours.forEach((type, c) => _log('contorno ${type.name}: ${c?.points.length ?? 0} pontos'));

    _log('headEulerAngleX: ${face.headEulerAngleX}');
    _log('headEulerAngleY: ${face.headEulerAngleY}');
    _log('headEulerAnglez: ${face.headEulerAngleZ}');
    _log('trakingID: ${face.trackingId}');
  }

  void _log(String message) => developer.log(message, name: _logName);

  FaceGeometry _buildGeometry(Face face, List<Point<int>> oval) {
    final contourns = <String, List<Point<int>>>{};
    face.contours.forEach((type, contour) {
     if (type == FaceContourType.face || contour == null) return;
     contourns[type.name] = contour.points;
    });

    final landmarks = <String, Point<int>>{
      for (final e in face.landmarks.entries)
        if (e.value != null) e.key.name: e.value!.position,
    };

    return FaceGeometry(faceOval: oval, contours: contourns, landmarks: landmarks);
  }

  Future<Size> _readImageSize(String imagePath) async {
    final image = await decodeImageFromList(await File(imagePath).readAsBytes());

    final size = Size(image.width.toDouble(), image.height.toDouble());
    image.dispose();

    return size;
  }
}