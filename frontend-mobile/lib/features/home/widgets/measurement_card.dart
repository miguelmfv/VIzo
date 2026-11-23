import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../shared/constants/formato_rotulos.dart';
import '../../../shared/themes/app_theme.dart';

/// Posicao desta captura entre as DUAS mais recentes, quando e uma delas.
///
/// Chumbado, autorizado pelo autor: sao duas palavras, nao uma regra de
/// negocio. Enum em vez de `String` para que nao exista um terceiro valor.
enum CapturaRecente { ultima, penultima }

class MeasurementCard extends StatelessWidget {
  /// Numero da captura na ordem de CAPTURA: a mais antiga e a 1.
  ///
  /// Substituiu o nome do titular, que se repetia em 100% dos cards -- o
  /// historico e de um titular so, entao o nome nao distinguia nada.
  final int captureNumber;

  /// Preenchido so nos dois cards do topo; `null` nos demais.
  final CapturaRecente? recencia;

  /// Formato do **rosto** e formato de **armação** do primeiro colocado, como
  /// o backend os resolve na listagem.
  ///
  /// São vocabulários diferentes: `quadrado` e `redondo` existem nos dois com
  /// sentidos distintos, então um nunca pode ser exibido no lugar do outro.
  ///
  /// Vêm nulos juntos quando não há recomendação utilizável, e aí o campo
  /// continua na tela com placeholder, em vez de sumir (decisão do autor).
  final String? faceFormat;
  final String? frameFormat;

  final String date;
  final int index; // usado para escalonar a animação de entrada
  final VoidCallback? onTap;

  static const String _placeholder = 'a definir';

  /// Rotulo do formato, em minuscula, ou o placeholder.
  ///
  /// A MESMA tabela da tela de detalhe (`rotuloDe*Visivel`), para que o card
  /// e o popup que ele abre nao escrevam o mesmo valor de duas formas. O que
  /// o card faz a mais e o `toLowerCase()`, e ele e deliberado:
  ///
  /// a tabela devolve o rotulo capitalizado porque na tela de detalhe cada
  /// rotulo e um campo proprio ("Formato do rosto: Oval"); aqui ele esta no
  /// meio de uma frase minuscula, e "rosto Oval . armacao Redonda" fica
  /// errado. Minusculizar no ponto de uso mantem UMA tabela: uma segunda, em
  /// caixa baixa, e a divida que esta correcao veio pagar.
  ///
  /// Nenhum dos dois vocabularios tem nome proprio nem sigla, entao nao ha
  /// rotulo que precise da maiuscula no meio da frase.
  ///
  /// `formato` nulo NAO passa por rotulo nenhum: o placeholder e texto da
  /// interface, nao valor do servidor, e nao esta em tabela de vocabulario.
  static String _rotulo(String? formato, String Function(String) comoRotulo) {
    if (formato == null) return _placeholder;
    return comoRotulo(formato).toLowerCase();
  }

  const MeasurementCard({
    super.key,
    required this.captureNumber,
    required this.date,
    required this.index,
    this.recencia,
    this.faceFormat,
    this.frameFormat,
    this.onTap,
  });

  /// Linha do titulo: "Captura 12 · última", "Captura 10".
  ///
  /// Mesmo separador " · " do par rosto/armacao logo abaixo, de proposito: as
  /// duas linhas do card passam a se ler da mesma forma, e a palavra fica no
  /// fim, onde nao empurra o numero -- que e o que distingue um card do outro.
  String get _titulo {
    switch (recencia) {
      case CapturaRecente.ultima:
        return 'Captura $captureNumber · última';
      case CapturaRecente.penultima:
        return 'Captura $captureNumber · penúltima';
      case null:
        return 'Captura $captureNumber';
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _titulo,
              style: GoogleFonts.dmSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'rosto ${_rotulo(faceFormat, rotuloDeRostoVisivel)} · '
              'armação ${_rotulo(frameFormat, rotuloDeArmacaoVisivel)}',
              style: GoogleFonts.dmSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                // Sem par, a linha desce para o tom de apoio mantendo tamanho
                // e peso: a AUSENCIA de dado nao pode pesar mais que o dado, e
                // no fim da lista sao dois placeholders seguidos.
                color: (faceFormat == null || frameFormat == null)
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              date,
              style: GoogleFonts.dmSans(
                fontSize: 10,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    )
        .animate(delay: Duration(milliseconds: 60 * index))
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.12, end: 0, duration: 300.ms, curve: Curves.easeOut);
  }
}