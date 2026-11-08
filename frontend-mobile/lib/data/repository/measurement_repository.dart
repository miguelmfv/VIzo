// lib/data/repository/measurement_repository.dart
//
// Contrato entre o ViewModel e a origem dos dados (API Django).
//
// A consulta de detalhe (getMeasurementDetail) já traz tudo que a tela
// precisa — incluindo as métricas usadas na seção "mostrar mais" — então
// não existe mais uma chamada separada de "full details".

import 'package:face_app/features/measurements/capture_payload.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../models/measurement_detail.dart';

abstract class MeasurementRepository {
  Future<List<MeasurementDetail>> getMeasurements();
  Future<MeasurementDetail> getMeasurementDetail(String measurementId);
  Future<MeasurementDetail> createMeasurement(CapturePayload payload);
}

/// Implementação real, usando o `ApiClient` já configurado (Dio + baseUrl
/// via AppConfig, interceptors de log/erro).
class ApiMeasurementRepository implements MeasurementRepository {
  final ApiClient apiClient;

  ApiMeasurementRepository({required this.apiClient});

  @override
  Future<List<MeasurementDetail>> getMeasurements() async {
    final data = await apiClient.get(ApiEndpoints.receberMeasurements);
    final rawList = _extractList(data);
    return rawList
        .map((e) => MeasurementDetail.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<MeasurementDetail> getMeasurementDetail(String measurementId) async {
    final data =
    await apiClient.get(ApiEndpoints.receberMeasurement(measurementId));
    final rawList = _extractList(data);
    if (rawList.isEmpty) {
      throw const ApiException(
        ApiFailure.unknown,
        details: 'Medição não encontrada.',
      );
    }
    return MeasurementDetail.fromJson(rawList.first as Map<String, dynamic>);
  }

  /// Normaliza a resposta do backend: pode vir como lista direta (`[...]`)
  /// ou paginada no formato DRF (`{count, next, previous, results: [...]}`),
  /// que é o formato que o endpoint de recomendações usa hoje.
  List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map<String, dynamic> && data['results'] is List) {
      return data['results'] as List;
    }
    return const [];
  }

  @override
  Future<MeasurementDetail> createMeasurement(CapturePayload payload) {
    throw UnimplementedError();
  }
}

/// Dados fake pra testar a tela sem depender do backend.
class MockMeasurementRepository implements MeasurementRepository {
  MeasurementDetail _buildFake(String id) {
    final now = DateTime.now();
    final measurement = Measurement(
      id: int.tryParse(id) ?? 2,
      clientCaptureId: '94fa4826-52fa-47be-965c-9a7baba63827',
      sessionId: '23774ead-b1cf-410f-8c38-1098bda7c44b',
      schemaVersion: 2,
      capturedAt: now.subtract(const Duration(minutes: 12)),
      createdAt: now,
      yaw: 0.59,
      pitch: 1.89,
      roll: -0.99,
      smilingProbability: 0.007,
      leftEyeOpenProbability: 0.994,
      rightEyeOpenProbability: 0.994,
      heightToWidthRatio: 1.3017,
      foreheadToFaceWidthRatio: 0.9447,
      jawToFaceWidthRatio: 0.7703,
      faceWidthToEyeDistanceRatio: 2.09,
      landmarks: const {
        'leftEye': FaceContourPoint(x: 189, y: 338),
        'rightEye': FaceContourPoint(x: 300, y: 339),
        'noseBase': FaceContourPoint(x: 246, y: 398),
      },
      faceContour: const [
        FaceContourPoint(x: 248, y: 236),
        FaceContourPoint(x: 328, y: 259),
        FaceContourPoint(x: 356, y: 326),
        FaceContourPoint(x: 310, y: 501),
        FaceContourPoint(x: 238, y: 538),
        FaceContourPoint(x: 162, y: 497),
        FaceContourPoint(x: 124, y: 373),
        FaceContourPoint(x: 165, y: 252),
      ],
      faceShape: 'Diamante',
    );

    return MeasurementDetail(
      id: measurement.id,
      recommendationUuid: '381ecb7f-1e1a-4bbe-8f04-b382c444dcf6',
      measurement: measurement,
      recommendedFormat: const RecommendedFormat(id: 3, name: 'diamond'),
    );
  }

  @override
  Future<List<MeasurementDetail>> getMeasurements() async {
    await Future.delayed(const Duration(milliseconds: 400));
    return [_buildFake('1'), _buildFake('2')];
  }

  @override
  Future<MeasurementDetail> getMeasurementDetail(String measurementId) async {
    await Future.delayed(const Duration(milliseconds: 400));
    return _buildFake(measurementId);
  }

  @override
  Future<MeasurementDetail> createMeasurement(CapturePayload payload) {
    throw UnimplementedError();
  }
}