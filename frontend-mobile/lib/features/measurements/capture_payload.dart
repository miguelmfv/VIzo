import 'dart:math';
import 'dart:ui' show Offset;

import 'package:face_app/core/device/app_metadata_provider.dart';
import 'package:face_app/features/face_analysis/face_analysis_result.dart';

import 'capture_session_tracker.dart';

/// Contrato PROVISÓRIO com a API. Quando o endpoint existir, este é o
/// ponto único a ajustar.
class CapturePayload {
  const CapturePayload({
    required this.clientCaptureId,
    required this.capturedAt,
    required this.app,
    required this.session,
    required this.lens,
    required this.flashEnabled,
    required this.result,
  });

  static const int schemaVersion = 2;

  /// UUID gerado no app. Permite reenviar a mesma captura sem duplicar
  /// (o backend deve tratar `client_capture_id` como único).
  final String clientCaptureId;
  final DateTime capturedAt;
  final AppMetaData app;
  final CaptureSessionMeta session;
  final String lens; // 'front' | 'back'
  final bool flashEnabled;
  final FaceAnalysisResult result;

  Map<String, dynamic> toJson() {
    final geometry = result.geometry;
    final quality = result.quality;
    List<int> pt(Point<int> p) => [p.x, p.y];

    return {
      'schema_version': schemaVersion,
      'client_capture_id': clientCaptureId,
      'captured_at': capturedAt.toUtc().toIso8601String(),
      'utc_offset_minutes': capturedAt.timeZoneOffset.inMinutes,
      'app': app.toJson(),
      'session': session.toJson(),
      'capture': {
        'lens': lens,
        'flash_enabled': flashEnabled,
        'image_width': result.imageSize.width.round(),
        'image_height': result.imageSize.height.round(),
        'analysis_ms': result.processingTime.inMilliseconds,
      },
      'pose': {'yaw': quality.yaw, 'pitch': quality.pitch, 'roll': quality.roll},
      'expression': {
        'smiling_probability': quality.smilingProbability,
        'left_eye_open_probability': quality.leftEyeOpenProbability,
        'right_eye_open_probability': quality.rightEyeOpenProbability,
      },
      'ratios': result.metrics.toJson(),
      'landmarks': {for (final e in geometry.landmarks.entries) e.key: pt(e.value)},
      'contours': {
        'face': geometry.faceOval.map(pt).toList(),
        for (final e in geometry.contours.entries) e.key: e.value.map(pt).toList(),
      },
    };
  }
}