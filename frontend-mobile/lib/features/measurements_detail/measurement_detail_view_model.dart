// lib/features/measurements_detail/measurement_detail_view_model.dart

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../data/models/measurement_detail.dart';
import '../../data/repository/measurement_repository.dart';

enum MeasurementDetailStatus { idle, loading, loaded, error }

class MeasurementDetailViewModel extends ChangeNotifier {
  final MeasurementRepository _repository;

  /// `client_capture_id` — o UUID gerado pelo app na captura. É a chave de
  /// busca do backend (`GET /api/v1/measurement/?uuid=...`), não a PK.
  final String clientCaptureId;

  MeasurementDetailViewModel({
    required MeasurementRepository repository,
    required this.clientCaptureId,
  }) : _repository = repository;

  MeasurementDetailStatus status = MeasurementDetailStatus.idle;

  /// A medição achatada, como o `MeasurementSerializer` a devolve.
  ///
  /// Antes era `MeasurementDetail?`, que modela uma RECOMMENDATION e exige
  /// `recommendation_uuid` / `recommended_format` — campos que este endpoint
  /// não devolve. `Measurement` casa campo a campo com a resposta real.
  Measurement? measurement;

  String? errorMessage;

  /// Controla só a exibição da seção "mostrar mais" — não dispara nenhuma
  /// chamada de rede, já que os dados completos vêm junto com a medição.
  bool isExpanded = false;

  Future<void> load() async {
    status = MeasurementDetailStatus.loading;
    errorMessage = null;
    notifyListeners();

    try {
      measurement = await _repository.getMeasurementDetail(clientCaptureId);
      status = MeasurementDetailStatus.loaded;
    } on ApiException catch (e) {
      errorMessage = e.failure.userMessage;
      status = MeasurementDetailStatus.error;
    } catch (_) {
      errorMessage = 'Não foi possível carregar os dados da medição.';
      status = MeasurementDetailStatus.error;
    }

    notifyListeners();
  }

  void toggleExpanded() {
    isExpanded = !isExpanded;
    notifyListeners();
  }

  /// Métricas cruas extraídas da própria medição, mostradas quando o
  /// usuário expande "mostrar mais". Mantidas num Map simples pra facilitar
  /// a renderização em lista na tela.
  Map<String, dynamic> get extraMetrics {
    final m = measurement;
    if (m == null) return const {};

    return {
      'Pose (yaw)': m.yaw,
      'Pose (pitch)': m.pitch,
      'Pose (roll)': m.roll,
      'Probabilidade sorrindo': m.smilingProbability,
      'Olho esquerdo aberto': m.leftEyeOpenProbability,
      'Olho direito aberto': m.rightEyeOpenProbability,
      'Altura / largura do rosto': m.heightToWidthRatio,
      'Testa / largura do rosto': m.foreheadToFaceWidthRatio,
      'Maxilar / largura do rosto': m.jawToFaceWidthRatio,
      'Largura do rosto / distância entre olhos': m.faceWidthToEyeDistanceRatio,
    };
  }
}
