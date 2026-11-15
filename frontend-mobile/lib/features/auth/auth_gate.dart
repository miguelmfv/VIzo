// lib/features/auth/auth_gate.dart
//
// Portão de sessão: quem não está logado não chega à câmera nem à home.
//
// É o único lugar do app que decide entre "login" e "app", e ele decide
// escutando o `SessionManager`. Isso dá três coisas de graça:
//
//  - login e cadastro não precisam navegar ("entrou" é um fato de sessão,
//    não um push de rota);
//  - o 401 vindo de QUALQUER requisição devolve o usuário ao login, porque
//    o `ApiClient` chama `sessionManager.clear()` e este widget reage;
//  - ao trocar de sessão, a `MainScaffold` é construída de novo (a `Key`
//    muda), então nenhuma tela fica com o histórico do usuário anterior.

import 'package:flutter/material.dart';

import '../../core/auth/session_manager.dart';
import '../../core/di/app_dependencies.dart';
import '../../core/navigation/main_scaffold.dart';
import '../../shared/themes/app_theme.dart';
import 'login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final SessionManager _sessionManager =
      AppDependencies.instance.sessionManager;

  @override
  void initState() {
    super.initState();
    // Lê a sessão persistida. Enquanto isso o status é `unknown` e a tela
    // mostra o splash — sem isso, quem já estava logado veria a tela de
    // login piscar a cada abertura do app.
    _sessionManager.restore();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _sessionManager,
      builder: (context, _) {
        switch (_sessionManager.status) {
          case SessionStatus.unknown:
            return const _SessionSplash();

          case SessionStatus.unauthenticated:
            return const LoginScreen();

          case SessionStatus.authenticated:
            return MainScaffold(
              // A chave amarra a árvore ao titular da sessão: ao entrar com
              // outra conta, o Flutter descarta a `MainScaffold` antiga em
              // vez de reaproveitá-la com o estado da anterior.
              key: ValueKey(_sessionManager.user?.publicId ?? 'session'),
            );
        }
      },
    );
  }
}

class _SessionSplash extends StatelessWidget {
  const _SessionSplash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
    );
  }
}
