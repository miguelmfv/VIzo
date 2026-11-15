// lib/core/auth/session_manager.dart
//
// Dono do estado de sessão do app. Três papéis:
//
//  1. Fonte de verdade para o portão de sessão (`AuthGate` escuta isto).
//  2. `tokenProvider` do `ApiClient` — é daqui que sai o Bearer.
//  3. Renovação do access token ANTES da requisição sair.
//
// Sobre (3): o briefing permitia não renovar automaticamente (o access vale
// 30 dias) e pedia para parar e perguntar se a renovação começasse a crescer
// para "interceptor com fila de requisições". A renovação aqui é de propósito
// *preventiva*, não reativa: `accessTokenForRequest` olha o `exp` do próprio
// JWT (decodificado localmente, sem rede) e, se faltar menos de um dia,
// renova antes de devolver o token. Isso evita por completo o retry de
// requisição em 401 — nada de fila, nada de repetir chamada, nada de
// interceptor com estado. Um `Future` único guarda contra renovações
// simultâneas.
//
// Se um 401 chegar mesmo assim (refresh vencido, token revogado no servidor),
// o caminho é o simples: `clear()` e o `AuthGate` devolve o usuário ao login.

import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../data/models/auth_session.dart';
import '../../data/repository/auth_repository.dart';
import '../network/api_exception.dart';
import 'session_store.dart';

enum SessionStatus {
  /// Ainda não se sabe — a sessão persistida está sendo lida do disco.
  unknown,
  authenticated,
  unauthenticated,
}

class SessionManager extends ChangeNotifier {
  SessionManager({
    required SessionStore store,
    required AuthRepository authRepository,
  })  : _store = store,
        _authRepository = authRepository;

  final SessionStore _store;
  final AuthRepository _authRepository;

  /// Margem de segurança: renova se o access expira dentro deste prazo.
  /// Com validade de 30 dias, um dia de folga é generoso e faz a renovação
  /// acontecer, na prática, uma vez por mês.
  static const Duration _renewWindow = Duration(days: 1);

  AuthSession? _session;
  SessionStatus _status = SessionStatus.unknown;
  Future<void>? _refreshing;

  AuthSession? get session => _session;
  AuthUser? get user => _session?.user;
  SessionStatus get status => _status;
  bool get isAuthenticated => _status == SessionStatus.authenticated;

  /// Lê a sessão persistida. Chamado uma vez, na abertura do app.
  Future<void> restore() async {
    final stored = await _store.read();
    _session = stored;
    _status = stored == null
        ? SessionStatus.unauthenticated
        : SessionStatus.authenticated;
    notifyListeners();
  }

  /// Entra na sessão (login ou cadastro bem-sucedido) e persiste.
  Future<void> start(AuthSession session) async {
    _session = session;
    _status = SessionStatus.authenticated;
    await _store.write(session);
    notifyListeners();
  }

  /// Sai da sessão: apaga os tokens e manda o usuário ao login.
  ///
  /// Não existe logout de servidor nesta rodada — o backend não tem a app
  /// `token_blacklist` instalada, então o refresh token permanece válido até
  /// expirar. Descartar localmente é o que há.
  Future<void> clear() async {
    _session = null;
    _status = SessionStatus.unauthenticated;
    await _store.clear();
    notifyListeners();
  }

  /// O `AuthTokenProvider` entregue ao `ApiClient`.
  Future<String?> accessTokenForRequest() async {
    var current = _session;
    if (current == null) return null;

    if (_expiresWithin(current.accessToken, _renewWindow)) {
      await _refreshOnce();
      current = _session;
    }

    return current?.accessToken;
  }

  /// Renova no máximo uma vez por vez: chamadas concorrentes aguardam o
  /// mesmo `Future` em vez de disparar vários POST /token/refresh/.
  Future<void> _refreshOnce() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _doRefresh() async {
    final current = _session;
    if (current == null) return;

    try {
      final renewed = await _authRepository.refresh(current);
      await start(renewed);
      _log('Access token renovado.');
    } on ApiException catch (e) {
      // Refresh recusado (401 token_not_valid) = sessão acabou de verdade.
      // Qualquer outro erro (rede, servidor) NÃO derruba a sessão: o token
      // atual pode muito bem ainda valer, e derrubar o usuário por falta de
      // internet seria pior que tentar de novo depois.
      if (e.failure == ApiFailure.unauthorized) {
        _log('Refresh recusado; encerrando a sessão.');
        await clear();
      } else {
        _log('Refresh falhou (${e.failure.name}); mantendo a sessão.');
      }
    }
  }

  /// Decodifica o payload do JWT e diz se ele expira dentro de [window].
  ///
  /// Leitura puramente local, sem validar assinatura — quem valida é o
  /// servidor. Serve só para decidir *quando* renovar. Se o token não for um
  /// JWT legível (é o caso do modo fake), devolve `false`: não renova e
  /// deixa o servidor decidir.
  static bool _expiresWithin(String token, Duration window) {
    final exp = _expiry(token);
    if (exp == null) return false;
    return DateTime.now().toUtc().add(window).isAfter(exp);
  }

  static DateTime? _expiry(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;

      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      ) as Map<String, dynamic>;

      final exp = payload['exp'];
      if (exp is! num) return null;

      return DateTime.fromMillisecondsSinceEpoch(
        exp.toInt() * 1000,
        isUtc: true,
      );
    } catch (_) {
      return null;
    }
  }

  void _log(String message) {
    if (!kDebugMode) return;
    developer.log(message, name: 'Session');
  }
}
