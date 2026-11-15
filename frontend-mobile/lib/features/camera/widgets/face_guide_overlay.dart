import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// FaceGuideOverlay — guia de posicionamento facial sobre o preview da câmera.
///
/// Geometria (Rodada 2 / Tarefa 4 — D-22 e D-23):
/// - a largura do oval é uma FRAÇÃO da largura disponível ([widthFactor]),
///   não mais um tamanho fixo em pixels lógicos;
/// - a altura é a largura multiplicada por [heightFactor], preservando a
///   proporção 1.348 que o guia antigo de 230x310 já tinha;
/// - a posição é FIXA e centralizada: o guia não segue o rosto e não anima de
///   tamanho. A única animação é a opacidade das marcas (respiro).
///
/// Se a altura calculada não couber na área disponível, o guia é reduzido
/// mantendo a proporção — assim ele nunca é cortado pelo card.
class FaceGuideOverlay extends StatefulWidget {
  /// Fração da largura disponível ocupada pelo oval.
  static const double widthFactor = 0.85;

  /// Altura do oval = largura multiplicada por este fator.
  static const double heightFactor = 1.348;

  /// Folga vertical mínima entre o oval e as bordas do card.
  static const double _verticalSlack = 12.0;

  const FaceGuideOverlay({super.key, this.logGeometry = false});

  /// Quando true, imprime a geometria medida via `debugPrint`. Serve apenas
  /// para instrumentação manual; fica desligado por padrão.
  final bool logGeometry;

  @override
  State<FaceGuideOverlay> createState() => _FaceGuideOverlayState();
}

class _FaceGuideOverlayState extends State<FaceGuideOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _breath;
  String? _loggedGeometry;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);

    _breath = Tween<double>(begin: 0.45, end: 0.9).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Resolve o retângulo do oval dentro da área disponível.
  Rect _guideRect(Size area) {
    var width = area.width * FaceGuideOverlay.widthFactor;
    var height = width * FaceGuideOverlay.heightFactor;

    final maxHeight = area.height - FaceGuideOverlay._verticalSlack * 2;
    if (maxHeight > 0 && height > maxHeight) {
      // Não cabe em altura: reduz mantendo a proporção.
      height = maxHeight;
      width = height / FaceGuideOverlay.heightFactor;
    }

    return Rect.fromCenter(
      center: area.center(Offset.zero),
      width: width,
      height: height,
    );
  }

  void _maybeLog(Size area, Rect rect) {
    if (!widget.logGeometry || !kDebugMode) return;
    final line = 'area=${area.width.toStringAsFixed(1)}x'
        '${area.height.toStringAsFixed(1)} '
        'oval=${rect.width.toStringAsFixed(1)}x'
        '${rect.height.toStringAsFixed(1)} '
        'fracaoLargura=${(rect.width / area.width).toStringAsFixed(4)} '
        'razaoOval=${(rect.height / rect.width).toStringAsFixed(4)}';
    if (line == _loggedGeometry) return;
    _loggedGeometry = line;
    debugPrint('[T4-guia] $line');
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(constraints.maxWidth, constraints.maxHeight);
        if (!area.isFinite || area.isEmpty) return const SizedBox.shrink();

        final rect = _guideRect(area);
        _maybeLog(area, rect);

        return AnimatedBuilder(
          animation: _breath,
          builder: (context, _) {
            return CustomPaint(
              size: area,
              painter: _FaceGuidePainter(guide: rect, breath: _breath.value),
            );
          },
        );
      },
    );
  }
}

/// Pinta o guia inteiro em uma passada de canvas: scrim escurecido fora do
/// oval, traço do oval, quatro marcas nas diagonais e os cantos do card.
class _FaceGuidePainter extends CustomPainter {
  _FaceGuidePainter({required this.guide, required this.breath});

  final Rect guide;
  final double breath;

  /// O card é cortado por um ClipRRect de raio 24. Recuando 12 para dentro,
  /// o raio concêntrico é 24 - 12 = 12 — é o que mantém as marcas paralelas
  /// à borda arredondada em vez de cruzá-la.
  static const double _cardInset = 12.0;
  static const double _cornerRadius = 12.0;
  static const double _cornerArm = 18.0;

  @override
  void paint(Canvas canvas, Size size) {
    _paintScrim(canvas, size);
    _paintOvalStroke(canvas);
    _paintDiagonalMarks(canvas);
    _paintCardCorners(canvas, size);
  }

  /// Escurece tudo fora do oval, para o guia virar uma janela.
  void _paintScrim(Canvas canvas, Size size) {
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addOval(guide),
    );
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.38),
    );

    // Borda interna difusa: suaviza a transição do scrim para a imagem.
    canvas.drawPath(
      Path()..addOval(guide.deflate(1)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = Colors.black.withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
  }

  void _paintOvalStroke(Canvas canvas) {
    // Sombra escura por baixo do traço claro. É o que mantém a linha legível
    // quando o rosto ou o fundo são claros: branco sobre branco some, e foi
    // exatamente o que apareceu no primeiro teste em tela.
    canvas.drawOval(
      guide,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawOval(
      guide,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.45),
    );
  }

  /// Quatro arcos curtos centrados nas diagonais do oval. Substituem o
  /// tracejado inteiro: marcam o enquadramento sem riscar o rosto.
  void _paintDiagonalMarks(Canvas canvas) {
    const sweep = math.pi / 5; // 36 graus
    const centers = <double>[
      math.pi / 4,
      3 * math.pi / 4,
      5 * math.pi / 4,
      7 * math.pi / 4,
    ];

    // Mesma ideia do oval: halo escuro embaixo, traço claro em cima.
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = Colors.black.withValues(alpha: 0.30 * breath)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: breath);

    for (final center in centers) {
      final start = center - sweep / 2;
      canvas.drawArc(guide, start, sweep, false, halo);
      canvas.drawArc(guide, start, sweep, false, stroke);
    }
  }

  /// Cantos do card: arcos que acompanham o raio do ClipRRect, no lugar das
  /// quinas retas de antes.
  void _paintCardCorners(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.42);

    const r = _cornerRadius;
    const left = _cardInset;
    const top = _cardInset;
    final right = size.width - _cardInset;
    final bottom = size.height - _cardInset;

    // Cada canto: um quarto de arco mais dois braços retos.
    void corner(Offset pivot, int sx, int sy, double arcStart) {
      final arcRect = Rect.fromLTWH(
        pivot.dx + (sx > 0 ? 0 : -2 * r),
        pivot.dy + (sy > 0 ? 0 : -2 * r),
        2 * r,
        2 * r,
      );
      canvas.drawArc(arcRect, arcStart, math.pi / 2, false, paint);
      canvas.drawLine(
        Offset(pivot.dx + sx * r, pivot.dy),
        Offset(pivot.dx + sx * (r + _cornerArm), pivot.dy),
        paint,
      );
      canvas.drawLine(
        Offset(pivot.dx, pivot.dy + sy * r),
        Offset(pivot.dx, pivot.dy + sy * (r + _cornerArm)),
        paint,
      );
    }

    corner(const Offset(left, top), 1, 1, math.pi);
    corner(Offset(right, top), -1, 1, -math.pi / 2);
    corner(Offset(left, bottom), 1, -1, math.pi / 2);
    corner(Offset(right, bottom), -1, -1, 0);
  }

  @override
  bool shouldRepaint(_FaceGuidePainter old) =>
      old.breath != breath || old.guide != guide;
}
