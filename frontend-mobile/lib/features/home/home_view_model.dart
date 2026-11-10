// lib/features/home/home_view_model.dart

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../data/models/measurement_summary.dart';
import '../../data/repository/measurement_repository.dart';

enum HomeStatus { idle, loading, loaded, error }

class HomeViewModel extends ChangeNotifier {
  HomeViewModel({required this.repository});

  final MeasurementRepository repository;

  HomeStatus status = HomeStatus.idle;

  /// Resumos vindos do `MeasurementListSerializer` — não a recomendação.
  /// Antes esta lista era de `MeasurementDetail`, que exige
  /// `recommendation_uuid` e `recommended_format`: campos que o endpoint de
  /// listagem não devolve, então o parse estourava.
  List<MeasurementSummary> measurements = const [];

  String? errorMessage;

  Future<void> load() async {
    status = HomeStatus.loading;
    errorMessage = null;
    notifyListeners();

    try {
      measurements = await repository.getMeasurements();
      status = HomeStatus.loaded;
    } on ApiException catch (e) {
      status = HomeStatus.error;
      errorMessage = e.failure.userMessage;
    } catch (_) {
      status = HomeStatus.error;
      errorMessage = 'Não foi possível carregar suas medições.';
    }

    notifyListeners();
  }
}
