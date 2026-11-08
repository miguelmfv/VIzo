// lib/features/measurement_detail/measurement_detail_view_model.dart

import 'package:flutter/foundation.dart';
import '../../data/models/measurement_detail.dart';
import '../../data/repository/measurement_repository.dart';

enum MeasurementDetailStatus { idle, loading, loaded, error }

class MeasurementDetailViewModel extends ChangeNotifier {
  final MeasurementRepository _repository;
  final String measurementId;

  MeasurementDetailViewModel({
    required MeasurementRepository repository,
    required this.measurementId,
  }) : _repository = repository;

  MeasurementDetailStatus status = MeasurementDetailStatus.idle;
  MeasurementDetail? measurement;
  String? errorMessage;

  /// Controla só a exibição da seção "mostrar mais" — não dispara mais
  /// nenhuma chamada de rede, já que os dados completos vêm junto com a
  /// medição principal.
  bool isExpanded = false;

  Future<void> load() async {
    status = MeasurementDetailStatus.loading;
    errorMessage = null;
    notifyListeners();

    try {
      measurement = await _repository.getMeasurementDetail(measurementId);
      status = MeasurementDetailStatus.loaded;
    } catch (e) {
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
    final m = measurement?.measurement;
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
      'Largura do rosto / distância entre olhos':
      m.faceWidthToEyeDistanceRatio,
    };
  }
}