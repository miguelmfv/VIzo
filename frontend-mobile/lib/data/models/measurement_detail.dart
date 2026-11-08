// lib/data/models/measurement_detail.dart
//
// Entidades usadas pela tela de Detalhes da Medição.
//
// O que a tela chama de "measurement detail" é, na prática, uma
// Recommendation vinda do backend (endpoint de recomendações), que embute
// a Measurement original. Mantive o nome `MeasurementDetail` pra não
// quebrar o resto do app, mas o conteúdo agora reflete o JSON real:
//
// results[] -> { id, recommendation_uuid, measurement: {...},
//                recommended_format: {...}, recommended_frames: [...] }

/// Ponto [x, y] em pixels, relativo à resolução da foto original (não
/// normalizado). Usado tanto pra landmarks quanto pro contorno do rosto.
class FaceContourPoint {
  final int x;
  final int y;

  const FaceContourPoint({required this.x, required this.y});

  factory FaceContourPoint.fromJson(List<dynamic> pair) {
    return FaceContourPoint(
      x: (pair[0] as num).toInt(),
      y: (pair[1] as num).toInt(),
    );
  }
}

class Measurement {
  final int id;
  final String clientCaptureId;
  final String sessionId;
  final int schemaVersion;
  final DateTime capturedAt;
  final DateTime createdAt;

  final double yaw;
  final double pitch;
  final double roll;
  final double smilingProbability;
  final double leftEyeOpenProbability;
  final double rightEyeOpenProbability;

  final double heightToWidthRatio;
  final double foreheadToFaceWidthRatio;
  final double jawToFaceWidthRatio;
  final double faceWidthToEyeDistanceRatio;

  /// Pontos nomeados (leftEye, rightEar, noseBase, etc.) — só 10 pontos,
  /// leves, então mantidos por completo.
  final Map<String, FaceContourPoint> landmarks;

  /// Só o contorno do rosto é mantido aqui — os demais contornos (olhos,
  /// sobrancelhas, boca) vêm do backend mas são descartados no parse, já
  /// que essa tela não precisa deles.
  final List<FaceContourPoint> faceContour;

  /// Ainda não existe no JSON atual do backend. Deixei o campo pronto:
  /// quando o backend passar a enviar, só preenche sozinho via fromJson.
  final String? faceShape;

  const Measurement({
    required this.id,
    required this.clientCaptureId,
    required this.sessionId,
    required this.schemaVersion,
    required this.capturedAt,
    required this.createdAt,
    required this.yaw,
    required this.pitch,
    required this.roll,
    required this.smilingProbability,
    required this.leftEyeOpenProbability,
    required this.rightEyeOpenProbability,
    required this.heightToWidthRatio,
    required this.foreheadToFaceWidthRatio,
    required this.jawToFaceWidthRatio,
    required this.faceWidthToEyeDistanceRatio,
    this.landmarks = const {},
    this.faceContour = const [],
    this.faceShape,
  });

  factory Measurement.fromJson(Map<String, dynamic> json) {
    final landmarksRaw = json['landmarks'] as Map<String, dynamic>? ?? {};
    final contoursRaw = json['contours'] as Map<String, dynamic>? ?? {};
    final faceContourRaw = contoursRaw['face'] as List<dynamic>? ?? [];

    return Measurement(
      id: json['id'] as int,
      clientCaptureId: json['client_capture_id'] as String,
      sessionId: json['session_id'] as String,
      schemaVersion: json['schema_version'] as int,
      capturedAt: DateTime.parse(json['captured_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      yaw: (json['yaw'] as num).toDouble(),
      pitch: (json['pitch'] as num).toDouble(),
      roll: (json['roll'] as num).toDouble(),
      smilingProbability: (json['smiling_probability'] as num).toDouble(),
      leftEyeOpenProbability:
      (json['left_eye_open_probability'] as num).toDouble(),
      rightEyeOpenProbability:
      (json['right_eye_open_probability'] as num).toDouble(),
      heightToWidthRatio: (json['height_to_width_ratio'] as num).toDouble(),
      foreheadToFaceWidthRatio:
      (json['forehead_to_face_width_ratio'] as num).toDouble(),
      jawToFaceWidthRatio:
      (json['jaw_to_face_width_ratio'] as num).toDouble(),
      faceWidthToEyeDistanceRatio:
      (json['face_width_to_eye_distance_ratio'] as num).toDouble(),
      landmarks: landmarksRaw.map(
            (key, value) =>
            MapEntry(key, FaceContourPoint.fromJson(value as List<dynamic>)),
      ),
      faceContour: faceContourRaw
          .map((pair) => FaceContourPoint.fromJson(pair as List<dynamic>))
          .toList(),
      faceShape: json['face_shape'] as String?,
    );
  }
}

class RecommendedFormat {
  final int id;
  final String name;

  const RecommendedFormat({required this.id, required this.name});

  factory RecommendedFormat.fromJson(Map<String, dynamic> json) {
    return RecommendedFormat(
      id: json['id'] as int,
      name: json['name'] as String,
    );
  }
}

class MeasurementDetail {
  final int id;
  final String recommendationUuid;
  final Measurement measurement;
  final RecommendedFormat recommendedFormat;

  /// Formato ainda não definido pelo backend (lista vazia por enquanto).
  final List<dynamic> recommendedFrames;

  const MeasurementDetail({
    required this.id,
    required this.recommendationUuid,
    required this.measurement,
    required this.recommendedFormat,
    this.recommendedFrames = const [],
  });

  factory MeasurementDetail.fromJson(Map<String, dynamic> json) {
    return MeasurementDetail(
      id: json['id'] as int,
      recommendationUuid: json['recommendation_uuid'] as String,
      measurement:
      Measurement.fromJson(json['measurement'] as Map<String, dynamic>),
      recommendedFormat: RecommendedFormat.fromJson(
        json['recommended_format'] as Map<String, dynamic>,
      ),
      recommendedFrames: json['recommended_frames'] as List<dynamic>? ?? [],
    );
  }
}