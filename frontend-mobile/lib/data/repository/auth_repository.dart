// lib/data/repository/auth_repository.dart
//
// Contrato de autenticação. Confirmado campo a campo com o backend antes de
// implementar (ver `contexto/desenvolvimento/02-frontend-rodada-1.md`):
//
//   POST /token/          { email, password }
//       -> { access, refresh, user: { public_id, username, first_name, last_name } }
//   POST /token/refresh/  { refresh }
//       -> { access, refresh }        (ROTATE_REFRESH_TOKENS = True: salvar OS DOIS)
//   POST /api/v1/user/    { email, first_name, last_name?, password }
//       -> 201 { public_id, username, first_name, last_name }
//
// O campo de login é `email` (o backend usa USERNAME_FIELD = 'email').
// `username` NÃO deve ser enviado no cadastro: é derivado no servidor.

import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../models/auth_session.dart';

abstract class AuthRepository {
  /// Autentica e devolve a sessão. Lança [ApiException] em caso de falha.
  Future<AuthSession> login({
    required String email,
    required String password,
  });

  /// Cria a conta e já devolve a sessão autenticada.
  ///
  /// O `POST /api/v1/user/` não devolve tokens — só o usuário criado — então
  /// esta operação faz cadastro **seguido de** login, para o usuário não
  /// precisar digitar as credenciais duas vezes.
  Future<AuthSession> register({
    required String email,
    required String firstName,
    required String lastName,
    required String password,
  });

  /// Troca o refresh token por um par novo.
  Future<AuthSession> refresh(AuthSession current);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository({required this.apiClient});

  /// Precisa ser um `ApiClient` SEM `tokenProvider` e sem `onUnauthorized`:
  /// estas chamadas não levam Bearer (seria recursão no refresh) e um 401
  /// aqui significa "credencial errada", não "sessão expirada" — não deve
  /// disparar o logout global.
  final ApiClient apiClient;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final data = await apiClient.post(
      ApiEndpoints.login,
      body: {'email': email.trim(), 'password': password},
    );
    return AuthSession.fromLoginJson(data);
  }

  @override
  Future<AuthSession> register({
    required String email,
    required String firstName,
    required String lastName,
    required String password,
  }) async {
    await apiClient.post(
      ApiEndpoints.cadastro,
      body: {
        'email': email.trim(),
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'password': password,
      },
    );

    return login(email: email, password: password);
  }

  @override
  Future<AuthSession> refresh(AuthSession current) async {
    final data = await apiClient.post(
      ApiEndpoints.refreshToken,
      body: {'refresh': current.refreshToken},
    );

    final access = data['access'] as String?;
    if (access == null) {
      throw const ApiException(
        ApiFailure.unknown,
        details: 'Refresh sem campo "access".',
      );
    }

    // ROTATE_REFRESH_TOKENS = True devolve um refresh novo junto. Se um dia
    // a rotação for desligada no backend, o `??` preserva o atual.
    return current.copyWithTokens(
      accessToken: access,
      refreshToken: data['refresh'] as String?,
    );
  }
}

/// Autenticação de mentira para `--dart-define=USE_FAKE_API=true`.
///
/// Aceita qualquer e-mail com senha de 8+ caracteres, para que o fluxo
/// completo (login -> câmera -> envio) possa ser demonstrado sem backend.
class MockAuthRepository implements AuthRepository {
  static const _delay = Duration(milliseconds: 500);

  AuthSession _fakeSession({String firstName = 'Usuário', String lastName = 'Demo'}) {
    return AuthSession(
      accessToken: 'fake-access-token',
      refreshToken: 'fake-refresh-token',
      user: AuthUser(
        publicId: '00000000-0000-4000-8000-000000000000',
        username: 'usuario_demo',
        firstName: firstName,
        lastName: lastName,
      ),
    );
  }

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    await Future.delayed(_delay);

    if (password.length < 8) {
      throw const ApiException(
        ApiFailure.unauthorized,
        statusCode: 401,
        details: {'detail': 'No active account found with the given credentials'},
      );
    }

    return _fakeSession();
  }

  @override
  Future<AuthSession> register({
    required String email,
    required String firstName,
    required String lastName,
    required String password,
  }) async {
    await Future.delayed(_delay);

    if (password.length < 8) {
      throw const ApiException(
        ApiFailure.validation,
        statusCode: 400,
        details: {
          'password': ['This password is too short. It must contain at least 8 characters.'],
        },
      );
    }

    return _fakeSession(firstName: firstName, lastName: lastName);
  }

  @override
  Future<AuthSession> refresh(AuthSession current) async {
    await Future.delayed(_delay);
    return current;
  }
}
