// lib/data/models/auth_session.dart
//
// Sessão autenticada: o par de tokens JWT + o usuário que o backend devolve
// embutido na resposta de login.
//
// O objeto `user` vem dentro do POST /token/ por customização do backend
// (`CustomTokenObtainPairSerializer`), o que dispensa uma chamada extra
// depois do login. Ele tem EXATAMENTE quatro campos — public_id, username,
// first_name, last_name — e nenhum deles é o e-mail.

/// Usuário autenticado, como o backend o descreve.
///
/// `username` é DERIVADO no servidor (slug de first_name + last_name, com
/// sufixo `_1`, `_2`... em caso de colisão), então não serve como
/// identificador estável. Para identificar o titular, use [publicId].
class AuthUser {
  const AuthUser({
    required this.publicId,
    required this.username,
    required this.firstName,
    required this.lastName,
  });

  final String publicId;
  final String username;
  final String firstName;
  final String lastName;

  /// Nome para exibir na UI, com degradação: nome completo → primeiro nome
  /// → username.
  String get displayName {
    final full = '$firstName $lastName'.trim();
    if (full.isNotEmpty) return full;
    return username;
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      publicId: json['public_id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'public_id': publicId,
        'username': username,
        'first_name': firstName,
        'last_name': lastName,
      };
}

/// Tokens + usuário. É o que fica persistido entre execuções do app.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final AuthUser user;

  factory AuthSession.fromLoginJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['access'] as String,
      refreshToken: json['refresh'] as String,
      user: AuthUser.fromJson(
        json['user'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }

  /// `POST /token/refresh/` devolve apenas os tokens (e devolve os DOIS,
  /// porque `ROTATE_REFRESH_TOKENS = True`). O usuário é preservado da
  /// sessão anterior.
  AuthSession copyWithTokens({
    required String accessToken,
    String? refreshToken,
  }) {
    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      user: user,
    );
  }
}
