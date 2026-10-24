import 'dart:convert';

import 'package:face_app/core/network/api_client.dart';
import 'package:face_app/core/network/api_endpoints.dart';
import 'package:flutter/foundation.dart';

import 'capture_payload.dart';
import 'measurement_response.dart';

abstract class MeasurementsRepository {
  Future<MeasurementResponse> submit(CapturePayload payload);
}

class HttpMeasurementsRepository implements MeasurementsRepository {
  HttpMeasurementsRepository(this._api);
  final ApiClient _api;

  @override
  Future<MeasurementResponse> submit(CapturePayload payload) async {
    final json = await _api.post(ApiEndpoints.measurements, body: payload.toJson());
    return MeasurementResponse.fromJson(json);
  }
}

/// Usado enquanto o backend não existe: imprime o JSON que SERIA enviado.
/// Copie-o do console para modelar o serializer no Django.
class FakeMeasurementsRepository implements MeasurementsRepository {
  @override
  Future<MeasurementResponse> submit(CapturePayload payload) async {
    // Indentado, uma linha curta por item: evita truncamento do logcat.
    final pretty = const JsonEncoder.withIndent('  ').convert(payload.toJson());
    debugPrint('===== PAYkLOAD (fae) =====\n$pretty\n===== FIM =====');

    await Future<void>.delayed(const Duration(milliseconds: 800));
    return const MeasurementResponse(
      id: 'fake-1',
      faceShape: 'oval',
      frameSize: 'M',
      recommendedFrame: 'retangular',
    );
  }
}