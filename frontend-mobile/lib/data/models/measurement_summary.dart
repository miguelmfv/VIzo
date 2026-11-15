// lib/data/models/measurement_summary.dart
//
// Item do histórico, espelhando o `MeasurementListSerializer` do backend:
//
//   GET /api/v1/measurement/
//   -> { count, next, previous, results: [
//          { client_capture_id, user_name, captured_at }
//      ]}
//
// São só esses três campos. O model `MeasurementDetail`, que a listagem usava
// antes, descreve uma RECOMMENDATION (exige `recommendation_uuid`,
// `measurement` aninhado e `recommended_format`) e quebraria no parse — é a
// mesma incompatibilidade da decisão D-2, mas no caminho de leitura.

class MeasurementSummary {
  const MeasurementSummary({
    required this.clientCaptureId,
    required this.userName,
    required this.capturedAt,
  });

  /// UUID gerado pelo app na captura. É também a chave de busca do detalhe
  /// (`GET /api/v1/measurement/?uuid=...`) e a chave de idempotência do
  /// envio, então identifica a medição ponta a ponta.
  final String clientCaptureId;

  /// `get_full_name() or get_username()` no backend.
  final String userName;

  final DateTime capturedAt;

  factory MeasurementSummary.fromJson(Map<String, dynamic> json) {
    return MeasurementSummary(
      clientCaptureId: json['client_capture_id'] as String,
      userName: json['user_name'] as String? ?? '',
      capturedAt: DateTime.parse(json['captured_at'] as String),
    );
  }
}
