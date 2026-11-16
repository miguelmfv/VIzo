// lib/features/consent/consent_screen.dart
//
// Tela de consentimento, mostrada antes do formulário de cadastro (D-37).
// Tela cheia, não popup (D-38): o termo é longo e a recusa precisa ser uma
// decisão deliberada, não um toque fora de um card.
//
// Esta tela NÃO DECIDE NADA (D-43). Ela recebe `onAccept` e `onRefuse` e os
// chama. Não há `Navigator` aqui dentro, não há `SystemNavigator.pop()` e não
// há `exit(0)` — nada fecha o app (D-39). Quem liga os callbacks ao fluxo de
// autenticação é a integração, em `features/auth/`.
//
// Também não importa nada de `features/auth/`, de propósito: a fronteira entre
// os dois territórios é por arquivo.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../shared/themes/app_theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TEXTO PROVISÓRIO — RASCUNHO. O AUTOR SUBSTITUI ESTE CONTEÚDO MANUALMENTE.
//
// Nada aqui é texto jurídico e nada aqui foi revisado. Isto existe só para o
// autor ver o layout com conteúdo realista, do tamanho aproximado do termo de
// verdade, e cobre os pontos que o termo real vai tratar: uso da câmera, dado
// biométrico, processamento no próprio aparelho e o não envio da imagem.
//
// Só o texto muda. O layout não depende do tamanho dele: o corpo rola dentro
// do espaço que sobra e os dois botões ficam ancorados no rodapé, visíveis em
// qualquer tamanho de texto (provado com texto curto e longo — ver T3).
// ─────────────────────────────────────────────────────────────────────────────

const String kConsentTitle = 'Antes de criar sua conta';

const String kConsentSubtitle =
    'Leia e decida. Você pode recusar e continuar usando o login normalmente.';

// IMPORTANTE para quem for editar este texto: cada parágrafo é UMA linha só
// aqui no código, por mais longa que fique. Quebra de linha no meio de um
// parágrafo vira quebra de linha na tela, e o texto deixa de se reajustar à
// largura do aparelho — foi assim que a primeira versão saiu com linhas
// truncadas no meio da frase. Use linha em branco para separar parágrafos.
const String kConsentBody = '''
RASCUNHO — texto provisório, ainda não revisado. Será substituído pelo texto definitivo escrito pelo autor antes da entrega.

O que o Vizo faz
O Vizo tira uma foto do seu rosto pela câmera frontal e mede pontos do rosto para sugerir formatos de armação de óculos.

Uso da câmera
A câmera só é acionada quando você toca no botão de captura. O aplicativo não usa a câmera em segundo plano e não grava vídeo nem áudio.

Dado biométrico
As medidas do seu rosto são dado biométrico e, pela LGPD, dado pessoal sensível. Elas são usadas para gerar a sua medição e a recomendação de armação, e para nada além disso.

Processamento no próprio aparelho
A análise do rosto acontece dentro do seu celular. É o aparelho que detecta o rosto e calcula as medidas.

A imagem não é enviada
A foto não sai do aparelho e não é armazenada em servidor. O que é enviado para a sua conta são apenas as medidas calculadas, ligadas ao seu cadastro.

Sua decisão
Se você recusar, nenhuma conta é criada e nenhum dado é coletado. Você volta para a tela de login.
''';

const String kConsentAcceptLabel = 'Aceito e quero criar minha conta';
const String kConsentRefuseLabel = 'Não aceito';

// ─────────────────────────────────────────────────────────────────────────────
// Fim do texto provisório.
// ─────────────────────────────────────────────────────────────────────────────

/// Tela cheia de consentimento (D-38).
///
/// Estrutura: cabeçalho fixo, corpo rolável que ocupa o espaço restante, e
/// rodapé fixo com os dois botões. O rodapé está fora da área de rolagem, então
/// **os botões nunca somem** — nem com texto curto, nem com texto longo
/// (T1: "o usuário nunca deve precisar rolar até o fim para enxergar os botões").
///
/// Quando ainda há texto fora da tela, as bordas do corpo ganham um
/// esmaecimento e aparece uma seta para baixo: termo longo com rolagem
/// escondida é a forma clássica de ninguém ler.
class ConsentScreen extends StatefulWidget {
  /// Chamado quando o usuário aceita. A tela não navega: quem decide o que
  /// acontece depois é quem passou o callback.
  final VoidCallback onAccept;

  /// Chamado quando o usuário recusa. **Não fecha o app** (D-39) — quem trata
  /// é quem passou o callback.
  final VoidCallback onRefuse;

  /// Permite trocar o texto sem editar o arquivo — usado na prova de T3 para
  /// fotografar a tela com texto curto e com texto longo. Em produção fica
  /// `null` e vale o [kConsentBody].
  final String? body;

  const ConsentScreen({
    super.key,
    required this.onAccept,
    required this.onRefuse,
    this.body,
  });

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  final ScrollController _scrollController = ScrollController();

  /// Separados em dois `ValueNotifier` para que só o esmaecimento se
  /// reconstrua a cada quadro de rolagem, e não a tela inteira.
  final ValueNotifier<bool> _hasMoreAbove = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _hasMoreBelow = ValueNotifier<bool>(false);

  static const double _fadeHeight = 32;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateEdges);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateEdges);
    _scrollController.dispose();
    _hasMoreAbove.dispose();
    _hasMoreBelow.dispose();
    super.dispose();
  }

  /// Recalcula se há conteúdo fora da tela.
  ///
  /// Os `ValueNotifier` só notificam quando o valor muda, então chamar isto a
  /// cada quadro é barato e não gera reconstrução à toa.
  void _updateEdges() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    // Tolerância de 1px: evita o indicador piscar no fim da rolagem por causa
    // de arredondamento.
    _hasMoreAbove.value = position.extentBefore > 1;
    _hasMoreBelow.value = position.extentAfter > 1;
  }

  @override
  Widget build(BuildContext context) {
    // Cobre o primeiro quadro e qualquer mudança de tamanho do conteúdo
    // (texto trocado, rotação, fonte do sistema aumentada) sem depender de
    // notificação de rolagem — o usuário pode nunca rolar.
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateEdges());

    // O botão voltar do Android equivale a RECUSAR (decisão do Maestro).
    //
    // Sem isto, o voltar faz `pop` da rota e devolve o usuário a uma
    // `LoginScreen` que pode estar em modo cadastro — o formulário apareceria
    // sem o consentimento ter sido dado nem recusado, contornando a D-37
    // ("informado antes de fornecer o dado"). Como o voltar e a recusa têm o
    // mesmo destino pretendido, tratá-los igual não inventa semântica nova:
    // só fecha o buraco.
    //
    // `canPop: false` + `onRefuse()` mantém a regra de que esta tela não
    // navega: ela avisa, e quem trata a saída é quem passou o callback.
    // Bloquear o voltar foi descartado de propósito — prender alguém numa
    // tela de consentimento é o oposto de consentimento livre.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        widget.onRefuse();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _ConsentHeader(),

              // `Expanded` é o que ancora o rodapé: o corpo fica com o espaço que
              // sobra, seja ele grande (texto curto, sem rolagem) ou pequeno
              // (texto longo, com rolagem).
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Scrollbar(
                        controller: _scrollController,
                        child: SingleChildScrollView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                          child: Text(
                            widget.body ?? kConsentBody,
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              height: 1.6,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Esmaecimento no topo: indica texto já rolado para cima.
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _EdgeFade(
                        visible: _hasMoreAbove,
                        alignment: Alignment.topCenter,
                        height: _fadeHeight,
                      ),
                    ),

                    // Esmaecimento no rodapé + seta: indica que há mais abaixo.
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: _EdgeFade(
                        visible: _hasMoreBelow,
                        alignment: Alignment.bottomCenter,
                        height: _fadeHeight,
                        showChevron: true,
                      ),
                    ),
                  ],
                ),
              ),

              _ConsentFooter(
                onAccept: widget.onAccept,
                onRefuse: widget.onRefuse,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cabeçalho fixo: marca, título e uma linha de contexto.
class _ConsentHeader extends StatelessWidget {
  const _ConsentHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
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
                style: GoogleFonts.dmSerifDisplay(
                  fontSize: 22,
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            kConsentTitle,
            style: GoogleFonts.dmSerifDisplay(
              fontSize: 26,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            kConsentSubtitle,
            style: GoogleFonts.dmSans(
              fontSize: 13,
              height: 1.5,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Rodapé fixo com os dois botões (T1).
///
/// Aceitar é a ação primária, em `AppColors.accent`. Recusar é secundária e
/// discreta — mas ocupa a largura toda e tem rótulo explícito, para não virar
/// uma saída escondida.
class _ConsentFooter extends StatelessWidget {
  final VoidCallback onAccept;
  final VoidCallback onRefuse;

  const _ConsentFooter({required this.onAccept, required this.onRefuse});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: onAccept,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.black87,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              kConsentAcceptLabel,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRefuse,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textMuted,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              kConsentRefuseLabel,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Esmaecimento numa borda do corpo rolável, com seta opcional.
///
/// `IgnorePointer` para não roubar o gesto de rolagem. O gradiente termina em
/// `AppColors.background` com alpha 0 — e não em `Colors.transparent`, que é
/// preto transparente e mancharia a transição.
class _EdgeFade extends StatelessWidget {
  final ValueNotifier<bool> visible;
  final Alignment alignment;
  final double height;
  final bool showChevron;

  const _EdgeFade({
    required this.visible,
    required this.alignment,
    required this.height,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final isBottom = alignment == Alignment.bottomCenter;

    return IgnorePointer(
      child: ValueListenableBuilder<bool>(
        valueListenable: visible,
        builder: (context, isVisible, _) => AnimatedOpacity(
          opacity: isVisible ? 1 : 0,
          duration: const Duration(milliseconds: 150),
          child: Container(
            height: height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: isBottom ? Alignment.bottomCenter : Alignment.topCenter,
                end: isBottom ? Alignment.topCenter : Alignment.bottomCenter,
                colors: [
                  AppColors.background,
                  AppColors.background.withValues(alpha: 0),
                ],
              ),
            ),
            child: showChevron
                ? const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
