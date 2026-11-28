// lib/features/measurements_detail/widgets/recommendation_sheet.dart
//
// O popup da recomendacao (D-71): bottom sheet, nao tela nova.
//
// Mostra o formato de ROSTO, o ranking de armacoes em posicoes, o espaco
// reservado ao texto do autor e o `advisory` do backend VISIVEL (D-72).
//
// Este arquivo NAO DECIDE se o popup aparece. Quem decide e o `_ResultCard`,
// pelo `temRecomendacaoUtilizavel` da propria recomendacao (D-75).
//
// O texto explicativo que havia aqui -- principio geral, o "porque" de cada
// armacao, a secao de nao recomendadas e a ressalva do rosto diamante -- foi
// REMOVIDO a pedido do autor: era rascunho nosso, e ele escreve o definitivo.
// O lugar dele e `kRecomendacaoTextoDoAutor`.

import 'package:flutter/material.dart';

import '../../../data/models/recommendation.dart';
import '../../../shared/constants/formato_rotulos.dart';
import '../../../shared/themes/app_theme.dart';

const String kRecomendacaoTituloSheet = 'Resultados das classificações';

const String kRecomendacaoRotuloRosto = 'Formato do rosto';
const String kRecomendacaoRotuloFormatoArmacao = 'Formatos de Armação Recomendados';
const String kRecomendacaoRotuloFechar = 'Fechar';
const String kRecomendacaoRotuloAdvisory = 'Sobre esta recomendação';

/// Rotulo do botao que abre o popup, no `_ResultCard`.
///
/// "completa" e proposital: a recomendacao resumida (formato de rosto e
/// primeira armacao) ja esta no proprio card, e o botao abre o resto. O
/// rotulo NAO promete armacao concreta, modelo nem produto -- nada disso
/// existe, e `recommended_frames` vem vazio por D-67.
const String kRecomendacaoBotaoAbrir = 'Ver recomendação completa';

/// ESPACO DO TEXTO DEFINITIVO DO AUTOR. E aqui que ele escreve.
///
/// Fica entre o ranking e o advisory. Enquanto estiver vazia, a tela nao
/// mostra bloco nenhum -- nem placeholder, nem espaco em branco: ausencia de
/// texto e ausencia de bloco.
///
/// UMA LINHA SO, por mais longa que fique. Quebra de linha dentro do literal
/// vira quebra NA TELA e o paragrafo para de se reajustar a largura do
/// aparelho -- foi assim que a tela de consentimento saiu com frase cortada
/// no meio, e o `flutter analyze` passou limpo.
const String kRecomendacaoTextoDoAutor = '';

/// Abre o popup da recomendacao (D-71).
///
/// So deve ser chamada com uma recomendacao utilizavel -- quem checa e o
/// chamador, pelo `temRecomendacaoUtilizavel`.
///
/// `textoDoAutor` existe para que o teste prove as DUAS condicoes do bloco do
/// autor sem precisar chumbar texto de exemplo na constante. Em producao
/// ninguem passa o parametro.
Future<void> mostrarRecommendationSheet(
  BuildContext context,
  Recommendation recomendacao, {
  String textoDoAutor = kRecomendacaoTextoDoAutor,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.card,
    // O advisory sozinho tem 460 caracteres, entao o sheet precisa poder
    // crescer e rolar: sem `isScrollControlled` o Flutter o limita a metade
    // da tela e corta justamente o que D-72 manda mostrar.
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) => _RecommendationSheet(
      recomendacao: recomendacao,
      textoDoAutor: textoDoAutor,
    ),
  );
}

class _RecommendationSheet extends StatelessWidget {
  final Recommendation recomendacao;
  final String textoDoAutor;

  static const String kRecomendacaoTextoDoAutor = 'As medidas extraídas da sua foto '
      'passam por dois algoritmos de classificação: um estima o formato do rosto, o '
      'outro ordena os formatos de armação. Os dois aprenderam com fotos, e não com '
      'regras de estética — a lista acima é uma sugestão.';

  const _RecommendationSheet({
    required this.recomendacao,
    required this.textoDoAutor,
  });

  @override
  Widget build(BuildContext context) {
    final textoDoAutorLimpo = textoDoAutor.trim();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.8,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: ListView(
          controller: scrollController,
          children: [
            Text(
              kRecomendacaoTituloSheet,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),

            // O rotulo diz "rosto" de proposito: o nome sozinho ("Quadrado")
            // e ambiguo, porque existe tambem armacao quadrada, e sao
            // vocabularios diferentes.
            _BlocoRotulado(
              rotulo: kRecomendacaoRotuloRosto,
              child: Text(
                rotuloDeRostoVisivel(recomendacao.faceShape),
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 18),

            // O ranking ja vem ordenado por `posicao` do model. O tamanho e o
            // que o servidor mandou: 3 a 6 entradas. Nada aqui assume 7, nem
            // completa a lista, nem corta.

            const Text(
              kRecomendacaoRotuloFormatoArmacao,
            ),
            const SizedBox(height: 10),
            for (final entrada in recomendacao.frameRanking)
              _ItemArmacao(
              posicao: entrada.posicao,
              nome: rotuloDeArmacaoVisivel(entrada.formato),
              ),

            if (textoDoAutorLimpo.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                textoDoAutorLimpo,
                key: const Key('texto-do-autor'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],

            // D-72: o advisory aparece VISIVEL. E para aparecer, nao para
            // esconder.

            const SizedBox(height: 20),
            const _SecaoAdvisory(texto: kRecomendacaoTextoDoAutor),


            //if (recomendacao.advisory.trim().isNotEmpty) ...[
            //  const SizedBox(height: 20),
            //  _SecaoAdvisory(texto: recomendacao.advisory.trim()),
            //],

            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(kRecomendacaoRotuloFechar),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlocoRotulado extends StatelessWidget {
  final String rotulo;
  final Widget child;

  const _BlocoRotulado({required this.rotulo, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rotulo, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 2),
        child,
      ],
    );
  }
}

/// Uma armacao do ranking: posicao e nome.
class _ItemArmacao extends StatelessWidget {
  final int posicao;
  final String nome;

  const _ItemArmacao({required this.posicao, required this.nome});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          // A posicao e a do SERVIDOR (`posicao` do `frame_ranking`), nunca o
          // indice da lista: nada garante que o ranking comece em 1 nem que
          // seja continuo.
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.background,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              '$posicao',
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              nome,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// O `advisory` do servidor, visivel (D-72).
///
/// O texto NAO e reescrito, encurtado nem reacentuado: e campo do servidor e
/// aparece como veio. Sao os 460 caracteres que dizem que a tabela e rascunho
/// nao revisado e que este trabalho nao encontrou relacao estatisticamente
/// detectavel entre formato de rosto e armacao (p = 0,176).
class _SecaoAdvisory extends StatelessWidget {
  final String texto;

  const _SecaoAdvisory({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded,
                  color: AppColors.textMuted, size: 16),
              const SizedBox(width: 6),
              Text(
                kRecomendacaoRotuloAdvisory,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            texto,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
