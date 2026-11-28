// lib/features/auth/login_screen.dart
//
// Tela única de autenticação, com dois modos (entrar / criar conta).
// Segue o design system existente (AppColors + DM Serif Display / DM Sans),
// sem introduzir componente ou cor nova.

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/di/app_dependencies.dart';
import '../../shared/themes/app_theme.dart';
import '../consent/consent_screen.dart';
import 'auth_view_model.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final AuthViewModel _viewModel;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();

  bool _obscurePassword = true;

  /// Trava de resposta única do consentimento.
  ///
  /// A `ConsentScreen` usa `PopScope(canPop: false)` e chama `onRefuse` a
  /// **cada** toque no voltar do sistema, sem sair sozinha. Dois toques
  /// rápidos chamariam o `pop` duas vezes, e o segundo sairia da própria
  /// `LoginScreen` — que é a raiz do `AuthGate`, não uma rota empilhada.
  bool _consentAnswered = false;

  @override
  void initState() {
    super.initState();
    _viewModel = AuthViewModel(
      authRepository: AppDependencies.instance.authRepository,
      sessionManager: AppDependencies.instance.sessionManager,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Fecha o teclado para a mensagem de erro não ficar escondida atrás dele.
    FocusScope.of(context).unfocus();

    // Em caso de sucesso não há navegação aqui: o `AuthGate` escuta o
    // `SessionManager` e troca a tela sozinho.
    await _viewModel.submit(
      email: _emailController.text,
      password: _passwordController.text,
      firstName: _firstNameController.text,
      lastName: _lastNameController.text,
    );
  }

  /// Intercepta a ida para o modo cadastro: o termo aparece **antes** do
  /// formulário (D-37).
  ///
  /// A interceptação é aqui, no chamador, e não dentro do `toggleMode()`: o
  /// `AuthViewModel` é um `ChangeNotifier` sem `BuildContext`, e a tela cheia
  /// da D-38 precisa de `Navigator`. Interceptar aqui deixa o ViewModel
  /// intocado — nenhum campo novo, nenhuma mudança de contrato.
  ///
  /// Nada é persistido (D-40): o estado vive só na pilha de navegação, então
  /// alternar de novo para cadastro mostra o termo de novo.
  Future<void> _onToggleRequested() async {
    // Voltando de cadastro para login não há o que consentir. O mesmo botão
    // alterna nos dois sentidos, e só a ida pede o termo.
    if (_viewModel.isRegistering) {
      _viewModel.toggleMode();
      return;
    }

    FocusScope.of(context).unfocus();
    _consentAnswered = false;

    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        // Passo modal: entra de baixo para cima, como uma etapa que exige
        // resposta, em vez de uma navegação lateral qualquer.
        fullscreenDialog: true,
        builder: (routeContext) => ConsentScreen(
          onAccept: () => _answerConsent(routeContext, true),
          onRefuse: () => _answerConsent(routeContext, false),
        ),
      ),
    );

    if (!mounted) return;

    // Recusa — ou o voltar do sistema, que a tela trata como recusa — não faz
    // nada: a `LoginScreen` **já está** em modo login, que é exatamente o
    // estado final que a D-39 pede. Sem `SystemNavigator.pop()`, sem `exit`,
    // sem tela intermediária.
    if (accepted ?? false) {
      _viewModel.toggleMode();
    }
  }

  /// Única saída da `ConsentScreen`: ela avisa, quem navega é esta tela.
  void _answerConsent(BuildContext routeContext, bool accepted) {
    if (_consentAnswered) return;
    _consentAnswered = true;
    Navigator.of(routeContext).pop(accepted);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) {
            final isRegistering = _viewModel.isRegistering;

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const _BrandMark(),
                  const SizedBox(height: 28),

                  Text(
                    isRegistering ? 'Criar sua conta' : 'Entrar na sua conta',
                    style: GoogleFonts.interTight(
                      fontSize: 26,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isRegistering
                        ? 'Suas medições ficam ligadas à sua conta.'
                        : 'Entre para enviar e ver as suas medições.',
                    style: GoogleFonts.interTight(
                      fontSize: 13,
                      color: AppColors.textMuted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),

                  if (isRegistering) ...[
                    _AuthField(
                      controller: _firstNameController,
                      label: 'Nome',
                      icon: Icons.person_outline_rounded,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.givenName],
                    ),
                    const SizedBox(height: 14),
                    _AuthField(
                      controller: _lastNameController,
                      label: 'Sobrenome (opcional)',
                      icon: Icons.person_outline_rounded,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.familyName],
                    ),
                    const SizedBox(height: 14),
                  ],

                  _AuthField(
                    controller: _emailController,
                    label: 'E-mail',
                    icon: Icons.mail_outline_rounded,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                  ),
                  const SizedBox(height: 14),

                  _AuthField(
                    controller: _passwordController,
                    label: 'Senha',
                    icon: Icons.lock_outline_rounded,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    autofillHints: const [AutofillHints.password],
                    suffix: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: AppColors.textMuted,
                        size: 20,
                      ),
                      onPressed: () => setState(
                        () => _obscurePassword = !_obscurePassword,
                      ),
                    ),
                  ),

                  if (_viewModel.errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _ErrorBanner(message: _viewModel.errorMessage!),
                  ],

                  const SizedBox(height: 24),
                  _SubmitButton(
                    label: isRegistering ? 'Criar conta' : 'Entrar',
                    isLoading: _viewModel.isSubmitting,
                    onPressed: _submit,
                  ),

                  const SizedBox(height: 18),
                  Center(
                    child: TextButton(
                      onPressed: _viewModel.isSubmitting
                          ? null
                          : _onToggleRequested,
                      child: Text(
                        isRegistering
                            ? 'Já tenho conta. Entrar'
                            : 'Não tenho conta. Criar agora',
                        style: GoogleFonts.interTight(
                          fontSize: 13,
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ).animate().fadeIn(duration: 350.ms),
            );
          },
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(
              colors: [AppColors.accent, AppColors.purple],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: const Icon(
            Icons.straighten_rounded,
            size: 20,
            color: Colors.black87,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          'VIzo',
          style: GoogleFonts.interTight(
            fontSize: 28,
            color: AppColors.accent,
          ),
        ),
      ],
    );
  }
}

class _AuthField extends StatelessWidget {
  const _AuthField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType,
    this.obscureText = false,
    this.textInputAction,
    this.onSubmitted,
    this.suffix,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscureText;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      autofillHints: autofillHints,
      style: GoogleFonts.interTight(
        fontSize: 14,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.interTight(
          fontSize: 13,
          color: AppColors.textMuted,
        ),
        prefixIcon: Icon(icon, color: AppColors.textMuted, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: AppColors.card,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.accent),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: AppColors.error, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.interTight(
                fontSize: 12.5,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  final String label;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        onPressed: isLoading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          disabledBackgroundColor: AppColors.border,
          foregroundColor: Colors.black87,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.black87,
                ),
              )
            : Text(
                label,
                style: GoogleFonts.interTight(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
      ),
    );
  }
}
