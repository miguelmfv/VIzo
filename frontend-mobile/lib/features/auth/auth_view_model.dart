// lib/features/auth/auth_view_model.dart

import 'package:flutter/foundation.dart';

import '../../core/auth/session_manager.dart';
import '../../core/network/api_exception.dart';
import '../../data/repository/auth_repository.dart';

/// A tela é uma só, com dois modos — não há rota separada de cadastro.
/// Motivo: os campos se sobrepõem quase todos (e-mail e senha), e um app
/// que acaba de ser instalado não tem como adivinhar se a pessoa já tem
/// conta. Trocar de modo não perde o que já foi digitado.
enum AuthMode { login, register }

class AuthViewModel extends ChangeNotifier {
  AuthViewModel({
    required AuthRepository authRepository,
    required SessionManager sessionManager,
  })  : _authRepository = authRepository,
        _sessionManager = sessionManager;

  final AuthRepository _authRepository;
  final SessionManager _sessionManager;

  AuthMode _mode = AuthMode.login;
  bool _isSubmitting = false;
  String? _errorMessage;

  AuthMode get mode => _mode;
  bool get isSubmitting => _isSubmitting;
  String? get errorMessage => _errorMessage;
  bool get isRegistering => _mode == AuthMode.register;

  void toggleMode() {
    _mode = isRegistering ? AuthMode.login : AuthMode.register;
    _errorMessage = null;
    notifyListeners();
  }

  /// Faz login ou cadastro, conforme o modo. Devolve `true` em caso de
  /// sucesso — quem muda de tela é o `AuthGate`, que escuta o
  /// `SessionManager`, então a tela não precisa navegar na mão.
  Future<bool> submit({
    required String email,
    required String password,
    String firstName = '',
    String lastName = '',
  }) async {
    if (_isSubmitting) return false;

    final validation = _validate(
      email: email,
      password: password,
      firstName: firstName,
    );
    if (validation != null) {
      _errorMessage = validation;
      notifyListeners();
      return false;
    }

    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final session = isRegistering
          ? await _authRepository.register(
              email: email,
              firstName: firstName,
              lastName: lastName,
              password: password,
            )
          : await _authRepository.login(email: email, password: password);

      await _sessionManager.start(session);
      return true;
    } on ApiException catch (e) {
      _errorMessage = _messageFor(e);
      return false;
    } catch (e) {
      _errorMessage = ApiFailure.unknown.userMessage;
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  String? _validate({
    required String email,
    required String password,
    required String firstName,
  }) {
    if (email.trim().isEmpty) return 'Informe o seu e-mail.';
    if (!email.contains('@')) return 'E-mail inválido.';
    if (password.isEmpty) return 'Informe a sua senha.';

    if (isRegistering) {
      if (firstName.trim().isEmpty) return 'Informe o seu nome.';
      // Mesmo mínimo do validador do Django, só para não gastar uma ida ao
      // servidor com o erro mais previsível do cadastro.
      if (password.length < 8) {
        return 'A senha precisa ter pelo menos 8 caracteres.';
      }
    }

    return null;
  }

  /// Traduz a falha para a tela de autenticação.
  ///
  /// Aqui o enum `ApiFailure` sozinho não serve para dois casos, e os dois
  /// são justamente os mais frequentes nesta tela:
  ///
  ///  - 401 em `/token/` significa "e-mail ou senha errados", não "sessão
  ///    inválida, faça login novamente" (a pessoa ESTÁ na tela de login);
  ///  - 400 no cadastro vem com o motivo real no corpo ("e-mail já
  ///    cadastrado", "senha muito curta"), e esconder isso atrás de "o
  ///    servidor recusou os dados enviados" deixa o usuário sem saída.
  ///
  /// Não é tratamento de erro paralelo: a exceção continua sendo a
  /// `ApiException` do `ApiClient`, e o `ApiFailure.userMessage` segue como
  /// fallback. O que isto faz é só formatar os detalhes que a exceção já
  /// carrega.
  String _messageFor(ApiException e) {
    if (e.failure == ApiFailure.unauthorized) {
      return 'E-mail ou senha incorretos.';
    }

    if (e.failure == ApiFailure.validation) {
      final fromBody = _firstFieldError(e.details);
      if (fromBody != null) return fromBody;
    }

    return e.failure.userMessage;
  }

  /// Extrai a primeira mensagem de um erro do DRF.
  ///
  /// O formato normal é `{campo: [mensagens]}`, mas em serializer aninhado o
  /// backend devolve `{campo: {subcampo: [mensagens]}}` — confirmado pelo
  /// backend com `{"expression": {"smiling_probability": [...]}}`. Por isso
  /// a descida é recursiva, e não um cast para `Map<String, List<String>>`:
  /// o valor do primeiro nível pode ser uma lista OU outro mapa.
  static String? _firstFieldError(Object? details, {int depth = 0}) {
    if (details is! Map || depth > 3) return null;

    for (final entry in details.entries) {
      final value = entry.value;
      final field = entry.key.toString();
      final label = _fieldLabels[field];

      String? message;
      if (value is List && value.isNotEmpty) {
        message = value.first.toString();
      } else if (value is String) {
        message = value;
      } else if (value is Map) {
        // Erro de campo aninhado: desce e aproveita a mensagem de lá.
        final nested = _firstFieldError(value, depth: depth + 1);
        if (nested == null) continue;
        return label == null ? nested : '$label - $nested';
      }

      if (message == null || message.isEmpty) continue;

      return label == null ? message : '$label: $message';
    }

    return null;
  }

  static const Map<String, String> _fieldLabels = {
    'email': 'E-mail',
    'password': 'Senha',
    'first_name': 'Nome',
    'last_name': 'Sobrenome',
  };
}
