// lib/features/measurements_detail/widgets/face_landmarks_sketch.dart
//
// Plota, num plano 2D minimalista, os pontos REAIS da medição.
//
// O que havia antes: dois caminhos de pintura, sendo que o único que
// rodava desenhava um `canvas.drawOval` com 20 pontos distribuídos por
// `cos/sin` num raio fixo, mais uma silhueta de ombros. Era geometria
// inventada — a tela instanciava `const FaceLandmarksSketch()` sem passar
// ponto nenhum, então a lista chegava vazia e o placeholder era o que o
// usuário sempre via. Decisão D-10: o desenho usa a medição.
//
// Decisão D-11: minimalista. Sem grade, sem eixos, sem números de pixel,
// sem legenda colorida. Cor por grupo de contorno, glow suave, landmarks
// em destaque por cima.
//
// Sistema de coordenadas: os pontos chegam em PIXELS da foto original e o
// backend não devolve `capture.image_width` / `image_height` (são
// `write_only` no serializer), então o enquadramento é feito pela caixa
// envolvente dos próprios pontos. Y NÃO é invertido — coordenada de imagem
// cresce para baixo, igual ao canvas do Flutter — e o desenho NÃO é
// espelhado: é um gráfico dos pontos como foram medidos, não um espelho da
// câmera frontal.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../data/models/measurement_detail.dart';
import '../../../shared/themes/app_theme.dart';

/// Paleta local do desenho.
///
/// Derivada da paleta do app, mas declarada AQUI: são cores de um gráfico,
/// não tokens de identidade visual, e `app_theme.dart` ficou intocado.
class _SketchPalette {
  const _SketchPalette._();

  static const face = AppColors.accent; // #4FFFB0 — protagonista
  static const eye = Color(0xFF5BC8FF);
  static const brow = AppColors.purple; // #7C6DFA
  static const lip = Color(0xFFFF7AA2);
  static const nose = AppColors.warning; // #FFB830
  static const cheek = Color(0xFF9AA3C0);

  /// Grupo que o ML Kit (ou um backend futuro) passe a mandar e que não
  /// caia em nenhuma regra: desenha em cinza em vez de desaparecer.
  static const unknown = Color(0xFF9AA3C0);

  static const landmark = AppColors.textPrimary;
}

/// Como um grupo de contorno é ligado.
enum _Topology {
  /// Liga o último ponto ao primeiro.
  closed,

  /// Polilinha simples, pontas soltas.
  open,
}

class _GroupStyle {
  const _GroupStyle({
    required this.color,
    required this.topology,
    required this.strokeWidth,
    required this.glowSigma,
    required this.glowAlpha,
  });

  final Color color;
  final _Topology topology;
  final double strokeWidth;
  final double glowSigma;
  final double glowAlpha;
}

class FaceLandmarksSketch extends StatelessWidget {
  const FaceLandmarksSketch({
    super.key,
    this.contours = const {},
    this.landmarks = const {},
  });

  /// Grupos de contorno (`Measurement.contours`): nome do grupo no ML Kit
  /// -> pontos, em pixels da foto original.
  final Map<String, List<FaceContourPoint>> contours;

  /// Pontos nomeados (`Measurement.landmarks`).
  final Map<String, FaceContourPoint> landmarks;

  /// Total de pontos plotados — usado pela legenda da tela.
  static int countPoints(
    Map<String, List<FaceContourPoint>> contours,
    Map<String, FaceContourPoint> landmarks,
  ) {
    var total = landmarks.length;
    for (final group in contours.values) {
      total += group.length;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final hasData = contours.values.any((g) => g.isNotEmpty) ||
        landmarks.isNotEmpty;

    // Rosto é mais alto que largo: a caixa quadrada de antes deixava faixa
    // morta nas laterais.
    return AspectRatio(
      aspectRatio: 4 / 5,
      child: hasData
          ? CustomPaint(
              painter: _FaceSketchPainter(
                contours: contours,
                landmarks: landmarks,
              ),
            )
          : const _EmptySketch(),
    );
  }
}

/// Estado vazio honesto.
///
/// Com D-10, o placeholder NÃO pode mais ser um rosto falso: desenhar um
/// oval de `cos/sin` no lugar de uma medição sem pontos é justamente a
/// mentira que esta tarefa veio corrigir. Então, sem pontos, a tela diz
/// que não há pontos.
class _EmptySketch extends StatelessWidget {
  const _EmptySketch();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.scatter_plot_outlined,
            size: 28,
            color: AppColors.textMuted.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 10),
          Text(
            'Sem pontos nesta medição',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _FaceSketchPainter extends CustomPainter {
  _FaceSketchPainter({required this.contours, required this.landmarks});

  final Map<String, List<FaceContourPoint>> contours;
  final Map<String, FaceContourPoint> landmarks;

  /// Margem interna: o glow é desenhado com blur, então precisa de folga
  /// para não ser cortado na borda do card.
  static const double _margin = 0.08;

  /// Ordem de pintura. O rosto vai primeiro (é a moldura), depois os
  /// detalhes internos, e os landmarks por último, sempre por cima.
  /// Grupo que não esteja nesta lista é pintado depois, em ordem de chave,
  /// para o desenho não depender da ordem do JSON.
  static const List<String> _paintOrder = [
    'face',
    'leftEyebrowTop',
    'leftEyebrowBottom',
    'rightEyebrowTop',
    'rightEyebrowBottom',
    'leftEye',
    'rightEye',
    'noseBridge',
    'noseBottom',
    'upperLipTop',
    'upperLipBottom',
    'lowerLipTop',
    'lowerLipBottom',
    'leftCheek',
    'rightCheek',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final frame = _Frame.fit(
      contours: contours,
      landmarks: landmarks,
      size: size,
      margin: _margin,
    );
    if (frame == null) return;

    for (final name in _orderedGroups()) {
      final points = contours[name];
      if (points == null || points.isEmpty) continue;
      _paintGroup(canvas, frame, name, points);
    }

    for (final point in landmarks.values) {
      _paintLandmark(canvas, frame.at(point));
    }
  }

  List<String> _orderedGroups() {
    final known = _paintOrder.where(contours.containsKey);
    final rest = contours.keys.where((k) => !_paintOrder.contains(k)).toList()
      ..sort();
    return [...known, ...rest];
  }

  void _paintGroup(
    Canvas canvas,
    _Frame frame,
    String name,
    List<FaceContourPoint> points,
  ) {
    final style = _styleFor(name);
    final offsets = points.map(frame.at).toList();

    // Um ponto só (`leftCheek`, `rightCheek`): polilinha de um ponto não
    // desenha nada, então vira um círculo. É o caso que passa batido.
    if (offsets.length == 1) {
      _paintDot(canvas, offsets.first, style.color,
          radius: 2.6, glowSigma: style.glowSigma, glowAlpha: style.glowAlpha);
      return;
    }

    final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (final offset in offsets.skip(1)) {
      path.lineTo(offset.dx, offset.dy);
    }
    // Com 2 pontos (`noseBridge`), fechar duplicaria o mesmo segmento: não
    // fecha, independente da topologia nominal do grupo.
    if (style.topology == _Topology.closed && offsets.length > 2) {
      path.close();
    }

    if (style.glowAlpha > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = style.color.withValues(alpha: style.glowAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = style.strokeWidth * 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = ui.MaskFilter.blur(BlurStyle.normal, style.glowSigma),
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = style.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Os vértices como pontinhos sobre a linha: é o que dá a leitura de
    // "gráfico plotado" mesmo sem grade nem eixos.
    final vertexPaint = Paint()..color = style.color.withValues(alpha: 0.9);
    for (final offset in offsets) {
      canvas.drawCircle(offset, 1.6, vertexPaint);
    }
  }

  void _paintLandmark(Canvas canvas, Offset center) {
    // Halo primeiro, para o ponto não se perder sobre uma linha de contorno
    // da mesma região (landmark `leftEye` cai dentro do contorno `leftEye`).
    canvas.drawCircle(
      center,
      5.5,
      Paint()
        ..color = _SketchPalette.landmark.withValues(alpha: 0.22)
        ..maskFilter = const ui.MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(
      center,
      3.4,
      Paint()..color = AppColors.card.withValues(alpha: 0.9),
    );
    canvas.drawCircle(center, 2.4, Paint()..color = _SketchPalette.landmark);
  }

  void _paintDot(
    Canvas canvas,
    Offset center,
    Color color, {
    required double radius,
    required double glowSigma,
    required double glowAlpha,
  }) {
    if (glowAlpha > 0) {
      canvas.drawCircle(
        center,
        radius * 2.2,
        Paint()
          ..color = color.withValues(alpha: glowAlpha)
          ..maskFilter = ui.MaskFilter.blur(BlurStyle.normal, glowSigma),
      );
    }
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  /// Cor e topologia por grupo.
  ///
  /// A ORDEM dos testes importa: 'leftEyebrowTop' contém 'eye', então
  /// sobrancelha tem de ser testada ANTES de olho, ou as sobrancelhas
  /// saem com a cor dos olhos.
  static _GroupStyle _styleFor(String name) {
    final key = name.toLowerCase();

    if (key.contains('eyebrow')) {
      return const _GroupStyle(
        color: _SketchPalette.brow,
        topology: _Topology.open,
        strokeWidth: 1.4,
        glowSigma: 2.5,
        glowAlpha: 0.12,
      );
    }
    if (key.contains('eye')) {
      return const _GroupStyle(
        color: _SketchPalette.eye,
        topology: _Topology.closed,
        strokeWidth: 1.4,
        glowSigma: 2.5,
        glowAlpha: 0.16,
      );
    }
    // DIVERGÊNCIA do briefing (T4), com evidência nas duas capturas em
    // contexto/desenvolvimento/imagens-rodada-2/: o briefing mandava FECHAR
    // os quatro grupos de lábio. Rodando no aparelho, fechar cada arco
    // acrescenta uma corda reta ligando canto a canto da boca; com quatro
    // arcos sobrepostos isso vira exatamente o rabisco que a regra de
    // topologia existe para evitar. Abertos, saem quatro arcos limpos.
    // Reverter é trocar esta única constante por `_Topology.closed`.
    if (key.contains('lip')) {
      return const _GroupStyle(
        color: _SketchPalette.lip,
        topology: _Topology.open,
        strokeWidth: 1.3,
        glowSigma: 2.5,
        glowAlpha: 0.14,
      );
    }
    if (key.contains('nose')) {
      return const _GroupStyle(
        color: _SketchPalette.nose,
        topology: _Topology.open,
        strokeWidth: 1.4,
        glowSigma: 2.5,
        glowAlpha: 0.12,
      );
    }
    if (key.contains('cheek')) {
      return const _GroupStyle(
        color: _SketchPalette.cheek,
        topology: _Topology.open,
        strokeWidth: 1.2,
        glowSigma: 2.0,
        glowAlpha: 0.14,
      );
    }
    if (key == 'face') {
      return const _GroupStyle(
        color: _SketchPalette.face,
        topology: _Topology.closed,
        strokeWidth: 2.2,
        glowSigma: 0,
        glowAlpha: 0,
      );
    }
    return const _GroupStyle(
      color: _SketchPalette.unknown,
      topology: _Topology.open,
      strokeWidth: 1.2,
      glowSigma: 0,
      glowAlpha: 0,
    );
  }

  @override
  bool shouldRepaint(covariant _FaceSketchPainter oldDelegate) {
    return !identical(oldDelegate.contours, contours) ||
        !identical(oldDelegate.landmarks, landmarks);
  }
}

/// Converte pixel da foto em pixel da tela, com ESCALA UNIFORME.
///
/// O código antigo normalizava cada eixo pela sua própria extensão
/// (`nx = (x - minX) / spanX`, `ny = (y - minY) / spanY`), o que esticava o
/// rosto até preencher a caixa. Num app cuja tese classifica FORMATO de
/// rosto por razões geométricas (`height_to_width_ratio`,
/// `jaw_to_face_width_ratio`), isso é erro de conteúdo e não só de
/// estética: um rosto oblongo e um redondo renderizariam idênticos. Aqui há
/// UM fator de escala para os dois eixos, e o resto do espaço vira margem
/// simétrica.
class _Frame {
  const _Frame._({
    required this.minX,
    required this.minY,
    required this.scale,
    required this.dx,
    required this.dy,
  });

  final double minX;
  final double minY;
  final double scale;
  final double dx;
  final double dy;

  Offset at(FaceContourPoint point) => Offset(
        dx + (point.x - minX) * scale,
        dy + (point.y - minY) * scale,
      );

  /// `null` quando não há ponto nenhum para enquadrar.
  static _Frame? fit({
    required Map<String, List<FaceContourPoint>> contours,
    required Map<String, FaceContourPoint> landmarks,
    required Size size,
    required double margin,
  }) {
    double? minX, maxX, minY, maxY;

    void include(FaceContourPoint p) {
      final x = p.x.toDouble();
      final y = p.y.toDouble();
      minX = (minX == null || x < minX!) ? x : minX;
      maxX = (maxX == null || x > maxX!) ? x : maxX;
      minY = (minY == null || y < minY!) ? y : minY;
      maxY = (maxY == null || y > maxY!) ? y : maxY;
    }

    for (final group in contours.values) {
      group.forEach(include);
    }
    landmarks.values.forEach(include);

    if (minX == null || size.width <= 0 || size.height <= 0) return null;

    final spanX = maxX! - minX!;
    final spanY = maxY! - minY!;
    final usableW = size.width * (1 - margin * 2);
    final usableH = size.height * (1 - margin * 2);

    // Todos os pontos sobrepostos (span 0 nos dois eixos) não tem caixa
    // para escalar: desenha em escala 1 e centraliza, em vez de dividir
    // por zero.
    if (spanX <= 0 && spanY <= 0) {
      return _Frame._(
        minX: minX!,
        minY: minY!,
        scale: 1,
        dx: size.width / 2,
        dy: size.height / 2,
      );
    }

    // Uma linha reta (span 0 em UM eixo) ainda escala pelo outro: o eixo
    // degenerado não entra no `min`, senão o fator vira infinito.
    final double scale;
    if (spanX <= 0) {
      scale = usableH / spanY;
    } else if (spanY <= 0) {
      scale = usableW / spanX;
    } else {
      scale = min(usableW / spanX, usableH / spanY);
    }

    return _Frame._(
      minX: minX!,
      minY: minY!,
      scale: scale,
      dx: (size.width - spanX * scale) / 2,
      dy: (size.height - spanY * scale) / 2,
    );
  }
}
