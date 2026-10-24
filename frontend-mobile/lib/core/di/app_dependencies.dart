import 'package:face_app/core/config/app_config.dart';
import 'package:face_app/core/device/app_metadata_provider.dart';
import 'package:face_app/core/network/api_client.dart';

import '../../features/measurements/measurement_repository.dart';

class AppDependencies {
  AppDependencies._();
  static final AppDependencies instance = AppDependencies._();

  late final ApiClient apiClient = ApiClient();
  late final AppMetadataProvider metadataProvider = AppMetadataProvider();
  late final MeasurementsRepository measurementsRepository = AppConfig.useFakeApi
      ? FakeMeasurementsRepository()
      : HttpMeasurementsRepository(apiClient);
}