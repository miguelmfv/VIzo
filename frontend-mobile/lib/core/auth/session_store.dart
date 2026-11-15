// lib/core/auth/session_store.dart
//
// Persistência da sessão em `shared_preferences` — a mesma dependência que
// o `AppMetadataProvider` já usa para o `installation_id`, então não entra
// pacote novo no projeto por causa do login.
//
// Nota de segurança, registrada de propósito: `shared_preferences` NÃO é
// armazenamento seguro. No Android é um XML no sandbox do app; em aparelho
// com root ou backup habilitado, o token é legível. O certo para token de
// autenticação seria `flutter_secure_storage` (Keystore/Keychain). Ficou
// como está porque adicionar dependência não estava no escopo desta rodada
// — está registrado em `contexto/desenvolvimento/02-frontend-rodada-1.md`
// como pendência conhecida.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/auth_session.dart';

class SessionStore {
  static const _accessKey = 'auth_access_token';
  static const _refreshKey = 'auth_refresh_token';
  static const _userKey = 'auth_user';

  Future<AuthSession?> read() async {
    final prefs = await SharedPreferences.getInstance();

    final access = prefs.getString(_accessKey);
    final refresh = prefs.getString(_refreshKey);
    if (access == null || refresh == null) return null;

    final rawUser = prefs.getString(_userKey);
    AuthUser user = const AuthUser(
      publicId: '',
      username: '',
      firstName: '',
      lastName: '',
    );

    if (rawUser != null) {
      try {
        user = AuthUser.fromJson(jsonDecode(rawUser) as Map<String, dynamic>);
      } on FormatException {
        // Dado corrompido não deve derrubar o app nem forçar logout: a
        // sessão vale pelos tokens, o usuário é só exibição.
      }
    }

    return AuthSession(
      accessToken: access,
      refreshToken: refresh,
      user: user,
    );
  }

  Future<void> write(AuthSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessKey, session.accessToken);
    await prefs.setString(_refreshKey, session.refreshToken);
    await prefs.setString(_userKey, jsonEncode(session.user.toJson()));
  }

  /// Apaga a sessão. O `installation_id` NÃO é apagado: ele identifica a
  /// instalação, não o titular, e precisa sobreviver ao logout para que a
  /// telemetria de captura continue coerente.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessKey);
    await prefs.remove(_refreshKey);
    await prefs.remove(_userKey);
  }
}
