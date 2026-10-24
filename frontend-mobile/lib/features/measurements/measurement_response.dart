/// PROVISÓRIO: campos que o app espera receber de volta.
class MeasurementResponse {
  const MeasurementResponse({this.id, this.faceShape, this.frameSize, this.recommendedFrame});

  final String? id;
  final String? faceShape;
  final String? frameSize;
  final String? recommendedFrame;

  factory MeasurementResponse.fromJson(Map<String, dynamic> json) => MeasurementResponse(
    id: json['id']?.toString(),
    faceShape: json['face_shape'] as String?,
    frameSize: json['frame_size'] as String?,
    recommendedFrame: json['recommended_frame'] as String?,
  );
}