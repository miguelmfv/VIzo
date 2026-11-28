// lib/features/profile/profile_screen.dart
//
// Tela de Perfil: identificação, resumo de uso, privacidade e sair.
//
// A aba já existia na barra de navegação, mas o destino era
// `Scaffold(body: Center(child: Text('Em breve')))`. Esta tela é o destino
// de verdade (decisão D-15), e passa a ser o único lugar de onde se sai da
// conta (decisão D-16 — o avatar do canto superior direito da home saiu).
//
// NÃO tem ViewModel próprio, de propósito: tudo que ela mostra já existe
// em dois objetos vivos — o `SessionManager` (quem está logado) e o
// `HomeViewModel` da `MainScaffold` (as medições). Como o `IndexedStack`
// mantém as duas abas montadas, um `ListenableBuilder` sobre o mesmo
// `HomeViewModel` faz o resumo acompanhar a home sem segunda chamada de
// rede.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/di/app_dependencies.dart';
import '../../data/models/measurement_summary.dart';
import '../../shared/constants/date_format.dart';
import '../../shared/themes/app_theme.dart';
import '../home/home_view_model.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.homeViewModel});

  /// O MESMO ViewModel da home, recebido por construtor. Esta tela não o
  /// cria e, portanto, também não o descarta — quem faz as duas coisas é a
  /// `MainScaffold`.
  final HomeViewModel homeViewModel;

  @override
  Widget build(BuildContext context) {
    final sessionManager = AppDependencies.instance.sessionManager;

    return Scaffold(
      backgroundColor: AppColors.background,

      // Mesmo cabeçalho de marca da home, para a troca de aba não dar um
      // salto visual. É uma duplicação pequena e deliberada: extrair um
      // widget comum exigiria remexer o AppBar da home, que esta tarefa
      // mandou não tocar além de remover o avatar.
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: const LinearGradient(
                  colors: [AppColors.accent, AppColors.purple],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Icon(
                Icons.straighten_rounded,
                size: 16,
                color: Colors.black87,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Vizo',
              style: GoogleFonts.interTight(
                fontSize: 22,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
        children: [
          Text(
            'Perfil',
            style: GoogleFonts.interTight(
              fontSize: 24,
              fontWeight: FontWeight.w200,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 20),
          ListenableBuilder(
            listenable: sessionManager,
            builder: (context, _) =>
                _Identity(displayName: sessionManager.user?.displayName),
          ),
          const SizedBox(height: 22),
          ListenableBuilder(
            listenable: homeViewModel,
            builder: (context, _) => _SummaryCard(viewModel: homeViewModel),
          ),
          const SizedBox(height: 14),
          const _PrivacyCard(),
          const SizedBox(height: 22),
          const _LogoutButton(),
        ],
      ),
    );
  }
}

/// Avatar com a inicial + nome.
///
/// Sem e-mail: o backend devolve exatamente quatro campos no login
/// (`public_id`, `username`, `first_name`, `last_name`) e nenhum é o
/// e-mail — está documentado em `auth_session.dart`.
class _Identity extends StatelessWidget {
  const _Identity({required this.displayName});

  final String? displayName;

  /// Primeira letra do nome, em maiúscula. Nome vazio não pode virar um
  /// `RangeError` na tela.
  String get _initial {
    final name = displayName?.trim() ?? '';
    if (name.isEmpty) return '?';
    return name.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 58,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.card,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border),
          ),
          child: Text(
            _initial,
            style: GoogleFonts.interTight(
              fontSize: 26,
              color: AppColors.accent,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            displayName?.trim().isNotEmpty == true
                ? displayName!.trim()
                : 'Sessão ativa',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ],
    );
  }
}

/// Resumo de uso: total de medições e data da mais recente.
///
/// O ponto importante aqui é NÃO afirmar "0 medições" quando o número é
/// desconhecido. Em `loading` ou `error` o valor é um traço: zero é um
/// fato, e afirmar um fato que não se sabe é o mesmo erro que o desenho
/// dos pontos cometia ao inventar um oval.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.viewModel});

  final HomeViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    const dash = '—';

    String total;
    String last;
    String? note;

    switch (viewModel.status) {
      case HomeStatus.idle:
      case HomeStatus.loading:
        total = dash;
        last = dash;
        note = 'carregando…';
      case HomeStatus.error:
        total = dash;
        last = dash;
        note = 'não foi possível carregar suas medições';
      case HomeStatus.loaded:
        final list = viewModel.measurements;
        total = '${list.length}';
        last = list.isEmpty ? dash : formatAbsoluteDate(_mostRecent(list));
        note = list.isEmpty ? 'nenhuma ainda' : null;
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 2 contra 3: a data ocupa muito mais caracteres que a
              // contagem e, com as colunas iguais, quebrava em duas linhas.
              Expanded(flex: 2, child: _Stat(label: 'Medições', value: total)),
              Container(width: 1, height: 38, color: AppColors.border),
              Expanded(flex: 3, child: _Stat(label: 'Última', value: last)),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 12),
            Text(note, style: Theme.of(context).textTheme.labelSmall),
          ],
        ],
      ),
    );
  }

  /// A mais recente POR DATA, não a primeira da lista: a ordenação é
  /// decidida pelo backend e o mock insere envios no começo. Perguntar à
  /// data é a única forma que não depende dessa ordem.
  static DateTime _mostRecent(List<MeasurementSummary> list) {
    var newest = list.first.capturedAt;
    for (final item in list) {
      if (item.capturedAt.isAfter(newest)) newest = item.capturedAt;
    }
    return newest;
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontFamily: 'InterTight',
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Transparência sobre o tratamento dos dados.
///
/// Cada afirmação aqui foi conferida no código antes de ser escrita:
///
///  - análise no aparelho  -> `face_detection_service.dart` (ML Kit
///    on-device, sem rede);
///  - nenhuma foto enviada -> `capture_payload.dart`, o `toJson` não tem
///    campo de imagem;
///  - foto apagada         -> `camera_page.dart`, `_deleteTempFile` num
///    `finally`, e `resizeToStandard` sobrescreve o mesmo arquivo, então
///    não sobra uma segunda cópia;
///  - o que é enviado      -> `capture_payload.dart` (landmarks, contours,
///    ratios, pose, expression) + `app_metadata_provider.dart`
///    (installation_id, versão, plataforma, fabricante, modelo);
///  - sair apaga do aparelho -> `session_manager.dart`, `clear()` +
///    `_store.clear()`.
///
/// E o que deliberadamente NÃO está escrito, porque seria falso: que os
/// dados são anônimos (são pseudonimizados — a medição fica ligada à
/// conta), que existe exclusão de dados (não existe) e que sair encerra a
/// sessão no servidor (não encerra: o backend não tem `token_blacklist`,
/// então o refresh token segue válido até expirar). Texto de privacidade
/// que exagera é pior que texto nenhum.
class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyMedium;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Seus dados', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded,
                  size: 18, color: AppColors.accent),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'A análise do seu rosto acontece no próprio aparelho, e '
                  'nenhuma foto é enviada.',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontFamily: 'InterTight',
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'A imagem usada na captura é apagada do aparelho logo após a '
            'análise. Para o servidor vão apenas pontos e medidas do rosto, '
            'junto com dados do aparelho e do app — identificador da '
            'instalação, versão, plataforma e modelo.',
            style: body,
          ),
          const SizedBox(height: 8),
          Text(
            'As medições ficam guardadas vinculadas à sua conta. Sair apaga '
            'a sessão deste aparelho. Para deletar a Conta, entre em contato com '
                'o Miguel.',
            style: body,
          ),
        ],
      ),
    );
  }
}

/// Sair da conta, com confirmação.
///
/// A confirmação é decisão do maestro, reversível: antes isto era um item
/// dentro de um menu suspenso, que já custava dois toques; um botão grande
/// na tela é um toque só, e sair sem querer obriga a digitar a senha de
/// novo.
class _LogoutButton extends StatelessWidget {
  const _LogoutButton();

  Future<void> _confirmAndLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          'Sair da conta?',
          style: Theme.of(dialogContext).textTheme.titleMedium,
        ),
        content: Text(
          'Você vai precisar entrar de novo com e-mail e senha.',
          style: Theme.of(dialogContext).textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Sair',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // O `AuthGate` escuta o SessionManager e troca a árvore pela tela de
    // login — esta tela é desmontada aqui. Por isso nada de `context`
    // depois desta linha.
    await AppDependencies.instance.sessionManager.clear();
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => _confirmAndLogout(context),
      icon: const Icon(Icons.logout_rounded, size: 18),
      label: const Text('Sair da conta'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.error,
        side: const BorderSide(color: AppColors.error),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        textStyle: const TextStyle(
          fontFamily: 'InterTight',
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Moldura dos cartões, igual à usada na tela de detalhe.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}
