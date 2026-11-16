import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../themes/app_theme.dart';

/// Tipo do aviso — define a cor do anel e do traço do card.
///
/// Decisões D-26..D-32 (Tarefa 5, rodada 2): o popup central substitui o
/// `SnackBar` do rodapé na tela de captura. Este arquivo é compartilhado e
/// **não importa nada de `features/`** de propósito: qualquer tela pode usá-lo.
enum AppAlertKind {
  error,
  info,
  success;

  /// A única fonte de cor é `AppColors` (nenhum literal `Color(0x…)` aqui).
  Color get color => switch (this) {
        AppAlertKind.error => AppColors.error,
        AppAlertKind.success => AppColors.success,
        AppAlertKind.info => AppColors.textMuted,
      };
}

/// Handle devolvido por [AppAlert.show], para fechar o popup à mão.
///
/// Serve ao caso D-29: o `onAction` do botão "Tentar de novo" **não** fecha o
/// popup por si; quem chamou decide se fecha, se troca por outro aviso ou se
/// deixa na tela.
class AppAlertHandle {
  AppAlertHandle._();

  final GlobalKey<_AppAlertLayerState> _layerKey =
      GlobalKey<_AppAlertLayerState>();
  OverlayEntry? _entry;

  /// `true` enquanto o popup está inserido no `Overlay`.
  bool get isVisible => _entry != null;

  /// Fecha com a animação de saída (fade + scale). Idempotente.
  void dismiss() {
    final state = _layerKey.currentState;
    if (state == null) {
      _removeNow();
      return;
    }
    state.dismiss();
  }

  /// Remove sem animação. Usado quando um `show` substitui o popup anterior
  /// (mesmo efeito do `hideCurrentSnackBar()` que havia na tela de captura).
  void _removeNow() {
    final entry = _entry;
    _entry = null;
    if (identical(AppAlert._current, this)) {
      AppAlert._current = null;
    }
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }
}

/// Card de aviso central: **anel em cima, texto embaixo, nada mais** (D-26).
///
/// Sem ícone e sem título — informação mínima. A única exceção é o botão da
/// D-29 ([actionLabel]), que só aparece na falha de envio.
///
/// Este widget é só a aparência; quem anima e conta o tempo é [show].
class AppAlert extends StatelessWidget {
  /// Texto do aviso. Já vem pronto e em português de quem chama (os enums de
  /// erro do app), então este widget não o reescreve.
  final String text;

  final AppAlertKind kind;

  /// Quanto do anel ainda está na tela: `1.0` = anel inteiro, `0.0` = esvaído.
  /// `null` ⇒ **não desenha anel nenhum** (caso D-29, sem contagem).
  final double? ringFraction;

  /// Rótulo do único botão permitido (D-29). `null` ⇒ sem botão.
  final String? actionLabel;
  final VoidCallback? onAction;

  const AppAlert({
    super.key,
    required this.text,
    this.kind = AppAlertKind.info,
    this.ringFraction,
    this.actionLabel,
    this.onAction,
  });

  /// Duração padrão da contagem (D-28).
  static const Duration defaultDuration = Duration(seconds: 5);

  /// Largura máxima do card — deixa folga lateral em tela de celular.
  static const double maxWidth = 300;

  static const double _ringSize = 30;

  static AppAlertHandle? _current;

  /// Mostra o popup central e devolve o handle para fechá-lo à mão.
  ///
  /// - [duration] `null` ⇒ **nenhum timer** é criado (nem um longo): sem anel e
  ///   sem contagem, fica até o usuário agir (D-29, falha de envio). Uma
  ///   [duration] zero ou negativa recebe o mesmo tratamento que `null`.
  /// - Chamar `show` com um popup já aberto **substitui** o anterior.
  /// - Um toque na barreira invisível ou no próprio card fecha antes do tempo
  ///   (D-27). O toque no botão dispara [onAction] e **não** fecha.
  /// - O [AppAlertHandle] devolvido sobrevive ao fim da contagem:
  ///   `dismiss()` é idempotente e seguro depois de o timer já ter removido o
  ///   popup. É o que permite à tela de captura esperar a duração, descartar
  ///   à mão e só então dar `pop` na rota (D-30) — o `Overlay` do `Navigator`
  ///   fica **acima** das rotas, logo o popup não morre junto com a tela.
  ///
  /// Não pode ser chamado durante o `build` — o `Overlay` não aceita inserção
  /// no meio de um frame. Use `addPostFrameCallback` nesse caso.
  static AppAlertHandle show(
    BuildContext context,
    String text, {
    AppAlertKind kind = AppAlertKind.info,
    Duration? duration = defaultDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _current?._removeNow();

    final overlay = Overlay.of(context);
    final handle = AppAlertHandle._();

    handle._entry = OverlayEntry(
      builder: (_) => _AppAlertLayer(
        key: handle._layerKey,
        text: text,
        kind: kind,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
        onFinished: handle._removeNow,
      ),
    );

    _current = handle;
    overlay.insert(handle._entry!);
    return handle;
  }

  @override
  Widget build(BuildContext context) {
    final color = kind.color;
    final fraction = ringFraction;

    return Material(
      // Só para o `TextButton` ter tinta: o `Overlay` não tem `Material`.
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          // O traço do card leva a cor do tipo por cima do token de borda, em
          // vez de escolher um dos dois: `Color.alphaBlend` combina
          // `AppColors.border` com a cor do `kind`.
          border: Border.all(
            color: Color.alphaBlend(
              color.withValues(alpha: 0.45),
              AppColors.border,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.background.withValues(alpha: 0.55),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (fraction != null) ...[
              SizedBox(
                width: _ringSize,
                height: _ringSize,
                child: CustomPaint(
                  painter: _AppAlertRingPainter(
                    fraction: fraction,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(
              text,
              textAlign: TextAlign.center,
              style: GoogleFonts.dmSans(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: color,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  actionLabel!,
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Camada do `Overlay`: barreira invisível + card animado + o relógio do anel.
class _AppAlertLayer extends StatefulWidget {
  final String text;
  final AppAlertKind kind;
  final Duration? duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onFinished;

  const _AppAlertLayer({
    super.key,
    required this.text,
    required this.kind,
    required this.duration,
    required this.actionLabel,
    required this.onAction,
    required this.onFinished,
  });

  @override
  State<_AppAlertLayer> createState() => _AppAlertLayerState();
}

class _AppAlertLayerState extends State<_AppAlertLayer>
    with TickerProviderStateMixin {
  // Curtas de propósito: a animação não é o conteúdo.
  static const Duration _inDuration = Duration(milliseconds: 180);
  static const Duration _outDuration = Duration(milliseconds: 140);

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: _inDuration,
    reverseDuration: _outDuration,
  );

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _entrance,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeIn,
  );

  late final Animation<double> _scale = Tween<double>(
    begin: 0.94,
    end: 1,
  ).animate(
    CurvedAnimation(
      parent: _entrance,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    ),
  );

  /// O relógio do anel. `null` quando `duration` é `null` (D-29).
  AnimationController? _clock;

  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _entrance.forward();

    final duration = widget.duration;
    if (duration != null && duration > Duration.zero) {
      _clock = AnimationController(vsync: this, duration: duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) dismiss();
        })
        ..forward();
    }
  }

  @override
  void dispose() {
    _clock?.dispose();
    _entrance.dispose();
    super.dispose();
  }

  void dismiss() {
    if (_closing) return;
    _closing = true;
    _clock?.stop();
    _entrance.reverse().whenCompleteOrCancel(widget.onFinished);
  }

  @override
  Widget build(BuildContext context) {
    final clock = _clock;

    return Stack(
      children: [
        // D-27: barreira em tela cheia, invisível (não escurece o fundo) e que
        // **consome** o toque — dispensar um erro não aciona o botão atrás.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: dismiss,
            child: const SizedBox.expand(),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: AnimatedBuilder(
              animation: Listenable.merge([_entrance, clock]),
              builder: (context, _) => Opacity(
                opacity: _opacity.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: _scale.value,
                  child: Semantics(
                    liveRegion: true,
                    child: GestureDetector(
                      // Toque no card também fecha (D-27). O toque no botão
                      // ganha a arena por ser o gesto mais interno.
                      onTap: dismiss,
                      child: AppAlert(
                        text: widget.text,
                        kind: widget.kind,
                        ringFraction: clock == null ? null : 1 - clock.value,
                        actionLabel: widget.actionLabel,
                        onAction: widget.onAction,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// O anel que se esvai (D-28 / T2).
///
/// Só traço (`PaintingStyle.stroke`), nunca preenchimento. Em `fraction == 1`
/// é um círculo fechado; conforme o tempo passa, `fraction` cai até `0` e o
/// anel some. O início do arco avança no sentido horário a partir do topo
/// (−π/2) e o sweep positivo encolhe de `2π` até `0`: a frente do apagamento
/// anda no horário, como o ponteiro de um relógio apagando por onde passa.
/// Curva **linear** — é um relógio, não um respiro.
class _AppAlertRingPainter extends CustomPainter {
  /// Quanto do anel ainda está na tela, de `1.0` a `0.0`.
  final double fraction;
  final Color color;

  const _AppAlertRingPainter({
    required this.fraction,
    required this.color,
  });

  static const double strokeWidth = 2.5;
  static const double _topAngle = -math.pi / 2;
  static const double _fullTurn = 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    // Trilha discreta, para o anel não flutuar no vazio.
    canvas.drawArc(
      rect,
      _topAngle,
      _fullTurn,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = color.withValues(alpha: 0.18),
    );

    final remaining = fraction.clamp(0.0, 1.0);
    if (remaining <= 0) return;

    final erased = _fullTurn * (1 - remaining);
    canvas.drawArc(
      rect,
      _topAngle + erased,
      _fullTurn * remaining,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_AppAlertRingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}
