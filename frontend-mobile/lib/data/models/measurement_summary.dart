// lib/data/models/measurement_summary.dart
//
// Item do histórico, espelhando o `MeasurementListSerializer` do backend:
//
//   GET /api/v1/measurement/
//   -> { count, next, previous, results: [
//          { client_capture_id, user_name, captured_at,
//            face_shape, top_frame_format }
//      ]}

class MeasurementSummary {
  const MeasurementSummary({
    required this.clientCaptureId,
    required this.userName,
    required this.capturedAt,
    this.faceShape,
    this.topFrameFormat,
  });

  /// UUID gerado pelo app na captura. É também a chave de busca do detalhe
  /// (`GET /api/v1/measurement/?uuid=...`) e a chave de idempotência do
  /// envio, então identifica a medição ponta a ponta.
  final String clientCaptureId;

  /// `get_full_name() or get_username()` no backend.
  final String userName;

  final DateTime capturedAt;

  /// Formato do **rosto** (4 valores: `diamante`, `oval`, `quadrado`,
  /// `redondo`) e primeiro colocado do ranking de formatos de **armação**
  /// (7 valores). São vocabulários distintos: `quadrado` e `redondo` existem
  /// nos dois com significados diferentes, e um não pode ser lido pelo outro.
  ///
  /// Vêm nulos **juntos** quando não há recomendação utilizável para a
  /// medição — é o backend que decide isso (D-75), não a tela.
  final String? faceShape;
  final String? topFrameFormat;

  factory MeasurementSummary.fromJson(Map<String, dynamic> json) {
    return MeasurementSummary(
      clientCaptureId: json['client_capture_id'] as String,
      userName: json['user_name'] as String? ?? '',
      capturedAt: DateTime.parse(json['captured_at'] as String),
      faceShape: _texto(json['face_shape']),
      topFrameFormat: _texto(json['top_frame_format']),
    );
  }

  /// Converte o campo em texto não vazio, ou `null`. String em branco é
  /// ausência de valor: exibi-la deixaria o card com a frase pela metade.
  static String? _texto(dynamic valor) {
    if (valor is! String) return null;
    final limpo = valor.trim();
    return limpo.isEmpty ? null : limpo;
  }
}
