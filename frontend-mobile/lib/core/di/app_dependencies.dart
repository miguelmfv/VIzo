// lib/core/di/app_dependencies.dart
//
// Container de dependências do app. Ordem de construção importa aqui, e os
// `late final` fazem com que cada peça seja criada na primeira vez que é
// pedida, já com as suas próprias dependências prontas:
//
//   authApiClient  (sem Bearer)
//        -> authRepository
//              -> sessionManager
//                    -> apiClient (COM Bearer e com logout em 401)
//                          -> measurementsRepository
//
// São DOIS `ApiClient` de propósito. O de autenticação não pode levar
// `tokenProvider` (pedir o token para renovar o token é recursão) nem
// `onUnauthorized` (um 401 em /token/ é "senha errada", não "sessão
// expirada", e não deve derrubar a sessão).

import 'dart:async';

import 'package:face_app/core/auth/session_manager.dart';
import 'package:face_app/core/auth/session_store.dart';
import 'package:face_app/core/config/app_config.dart';
import 'package:face_app/core/device/app_metadata_provider.dart';
import 'package:face_app/core/network/api_client.dart';

import '../../data/repository/auth_repository.dart';
import '../../data/repository/measurement_repository.dart';

class AppDependencies {
  AppDependencies._();
  static final AppDependencies instance = AppDependencies._();

  late final AppMetadataProvider metadataProvider = AppMetadataProvider();

  // ── Autenticação ───────────────────────────────────────────
  late final ApiClient authApiClient = ApiClient();

  late final AuthRepository authRepository = AppConfig.useFakeApi
      ? MockAuthRepository()
      : ApiAuthRepository(apiClient: authApiClient);

  late final SessionManager sessionManager = SessionManager(
    store: SessionStore(),
    authRepository: authRepository,
  );

  // ── Dados ──────────────────────────────────────────────────
  late final ApiClient apiClient = ApiClient(
    tokenProvider: sessionManager.accessTokenForRequest,
    onUnauthorized: () => unawaited(sessionManager.clear()),
  );

  late final MeasurementRepository measurementsRepository =
      AppConfig.useFakeApi
          ? MockMeasurementRepository()
          : ApiMeasurementRepository(apiClient: apiClient);
}
