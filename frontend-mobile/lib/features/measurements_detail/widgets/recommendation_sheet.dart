// lib/features/measurements_detail/widgets/recommendation_sheet.dart
//
// O popup da recomendacao (D-71): bottom sheet, nao tela nova.
//
// Mostra, em texto: o formato de ROSTO, os formatos de ARMACAO recomendados
// com o porque de cada um, os nao recomendados, e o `advisory` do backend
// VISIVEL (D-72).
//
// Este arquivo NAO DECIDE se o popup aparece. Quem decide e o `_ResultCard`,
// pelo `temRecomendacaoUtilizavel` da propria recomendacao (D-75). Aqui so
// existe a funcao que abre o sheet e os widgets que o desenham.

import 'package:flutter/material.dart';

import '../../../data/models/recommendation.dart';
import '../../../shared/themes/app_theme.dart';

// =============================================================================
// TEXTO PROVISORIO - RASCUNHO. O AUTOR SUBSTITUI ESTE CONTEUDO MANUALMENTE.
// =============================================================================
//
// Mesmo padrao de `features/consent/consent_screen.dart`: todo o texto que a
// tela mostra fica NESTE bloco, no topo do arquivo, e nenhum texto de
// interface fica espalhado pelos widgets la embaixo. Trocar o texto e trocar
// uma constante aqui.
//
// DE ONDE VEIO CADA COISA, para o autor saber o que esta revisando:
//
// - Os textos POSITIVOS (`kPorQueCombina`) sao derivados da tabela de
//   visagismo em `facial_metrics_analisys/src/vizo_rosto/visagismo.py`. Eles
//   NAO sao o campo `justificativa` cru daquela tabela: aquele campo e
//   aparato metodologico, fala de `F1`, `F2`, `F3` e de qual fonte contradiz
//   qual, e mostrar isso a quem usa o app seria errado. O que esta aqui e a
//   frase que descreve o EFEITO ESTETICO. O aparato continua onde pertence,
//   no repositorio de analise e na monografia.
//
// - Os textos de "NAO COMBINA" NAO EXISTEM, e a ausencia e deliberada
//   (D-70). Nenhuma fonte consultada diz que um formato *nao combina*: as
//   fontes apenas NAO O RECOMENDAM, o que e outra coisa. Inventar o motivo
//   violaria D-44. Entao o lugar deles tem um PLACEHOLDER declarado, e o
//   autor escreve o texto final a mao.
//
// - O `advisory` NAO esta aqui: ele vem do servidor e e mostrado como veio.
//   Ver `_SecaoAdvisory`.
//
// REGRA PARA QUEM EDITAR: cada paragrafo e UMA LINHA SO aqui no codigo, por
// mais longa que fique. Quebra de linha no meio de um paragrafo vira quebra de
// linha NA TELA, e o texto deixa de se reajustar a largura do aparelho -- foi
// exatamente assim que a primeira versao da tela de consentimento saiu com
// frase cortada no meio, e o `flutter analyze` passou limpo mesmo assim.

const String kRecomendacaoTituloSheet = 'Sua recomendação';

/// Banner de rascunho. Fica no TOPO do sheet, antes de qualquer recomendacao.
///
/// Ele e LOCAL de proposito, e nao o `advisory` do servidor: `advisory` tem
/// `default=""` no banco e pode chegar vazio, e a ressalva nao pode depender
/// de um campo que pode vir vazio. Os dois aparecem; este sempre.
const String kRecomendacaoBannerRascunho =
    'RASCUNHO — textos provisórios, ainda não revisados. Serão substituídos pelos textos definitivos escritos pelo autor antes da entrega.';

/// O principio geral, UMA VEZ, nao repetido por formato.
///
/// Esta chumbado aqui porque NAO VEM NA API: o contrato do recomendador tem o
/// campo `principio`, mas `criar_recomendacao()` grava so `face_shape`,
/// `frame_ranking` e `advisory` -- o `principio` nao esta no model nem no
/// serializer. E divida de backend conhecida, nao esquecimento daqui.
const String kRecomendacaoPrincipio =
    'O critério é o contraste geométrico: recomenda-se a armação cuja forma contrasta com a do rosto, para equilibrar o conjunto. Rosto anguloso pede armação curva; rosto curvo pede armação angulosa.';

/// PLACEHOLDER PADRAO dos nao recomendados (D-70).
///
/// Um texto so, igual para todos os formatos, e de proposito: escrever um
/// motivo por formato exigiria uma fonte que afirme que aquele formato NAO
/// combina, e nenhuma fonte consultada afirma isso de formato algum.
///
/// CASO QUE O AUTOR PRECISA SABER AO ESCREVER O TEXTO FINAL: a armacao
/// `coracao` aparece nesta lista para os QUATRO formatos de rosto, e por um
/// motivo diferente dos outros -- ela nao foi avaliada e reprovada para um
/// rosto especifico, ela simplesmente nao entra em ranking nenhum, porque
/// nenhuma fonte consultada recomenda armacao em formato de coracao para
/// rosto algum. O texto abaixo foi escrito para ser verdadeiro nos dois
/// casos, e e por isso que ele diz "nao estao entre os recomendados" em vez
/// de dizer que foram descartados.
const String kRecomendacaoNaoRecomendadosPlaceholder =
    'Estes formatos não estão entre os recomendados para este rosto pelas fontes consultadas. Isso não é o mesmo que dizer que eles não combinam: nenhuma das fontes afirma que um formato não combina com um rosto, elas apenas não o indicam. O texto definitivo sobre cada um destes formatos será escrito pelo autor.';

/// Ressalva por formato de ROSTO, quando a regra daquele formato e mais fraca
/// que a das outras. So `diamante` tem, e tem com motivo.
///
/// Sem isto, o rosto diamante fica com a MESMA aparencia de seguranca dos
/// outros tres na tela, e o dado nao sustenta isso: F1, a fonte mais crivel,
/// nao cobre rosto diamante, e as tres regras se apoiam em fonte comercial
/// que se contradiz tres vezes dentro da propria pagina. Os fatos deste texto
/// estao todos em `visagismo.py`; nenhum foi inventado aqui.
const Map<String, String> kRessalvaPorFormatoDeRosto = {
  'diamante':
      'Atenção: a recomendação para rosto diamante é a mais frágil desta tabela. A fonte mais confiável consultada não trata deste formato de rosto, e as três indicações abaixo se apoiam numa fonte comercial que se contradiz internamente. É prioridade de revisão do autor.',
};

/// Rotulo do formato de ROSTO. Vocabulario de ROSTO, 4 valores.
///
/// SEPARADO de [_rotuloDeArmacao] de proposito, e os dois NAO devem ser
/// unificados: `quadrado` e `redondo` existem nos DOIS vocabularios com
/// significados diferentes. Um `face_shape == "redondo"` nao tem relacao
/// nenhuma com a armacao `redondo`. Mapa unico convidaria a procurar um na
/// lista do outro.
const Map<String, String> _rotuloDeRosto = {
  'diamante': 'Diamante',
  'oval': 'Oval',
  'quadrado': 'Quadrado',
  'redondo': 'Redondo',
};

/// Rotulo do formato de ARMACAO. Vocabulario de ARMACAO, 7 valores.
const Map<String, String> _rotuloDeArmacao = {
  'quadrado': 'Quadrada',
  'retangular': 'Retangular',
  'redondo': 'Redonda',
  'ovalado': 'Ovalada',
  'gatinho': 'Gatinho',
  'aviador': 'Aviador',
  'coracao': 'Coração',
};

/// Os 7 formatos de ARMACAO que o dataset conhece, na ordem de
/// `FORMATOS_ARMACAO` de `visagismo.py`.
///
/// Serve para CALCULAR os nao recomendados: nao recomendados = estes 7 menos
/// o ranking que o servidor mandou. E calculado, e nao chumbado por formato
/// de rosto, para que editar a tabela de regras em `visagismo.py` continue
/// produzindo a lista certa aqui sem ninguem lembrar de atualizar dois
/// lugares.
const List<String> kFormatosArmacaoDataset = [
  'quadrado',
  'retangular',
  'redondo',
  'ovalado',
  'gatinho',
  'aviador',
  'coracao',
];

/// Por que cada formato de ARMACAO e indicado para cada formato de ROSTO.
///
/// Chave externa: formato de ROSTO. Chave interna: formato de ARMACAO. As
/// duas chaves sao de vocabularios diferentes, e a estrutura e assim
/// justamente para que nenhuma busca atravesse os dois.
///
/// O tamanho de cada mapa interno e o tamanho do ranking daquele rosto, e ele
/// VARIA: quadrado 4, redondo 4, oval 6, diamante 3. Nunca 7.
const Map<String, Map<String, String>> kPorQueCombina = {
  'quadrado': {
    'redondo':
        'Suaviza a mandíbula marcada e os ângulos fortes do rosto quadrado, por contraste de curva contra reta.',
    'ovalado':
        'Mesmo efeito de suavização do redondo, com linha um pouco mais discreta.',
    'aviador':
        'Linha curva na base, citada entre as indicadas para rosto quadrado.',
    'gatinho':
        'Linha ascendente nas extremidades, indicada para rosto quadrado.',
  },
  'redondo': {
    'retangular': 'Acrescenta linha reta e alonga o rosto redondo.',
    'quadrado':
        'Mesmo princípio do retangular: ângulo e estrutura contra a curva do rosto.',
    'gatinho':
        'Linha ascendente nas extremidades, citada explicitamente para rosto redondo.',
    'ovalado':
        'Sustentação fraca: mantido no fim do ranking e marcado como divergente.',
  },
  'oval': {
    'quadrado': 'Acrescenta definição a um rosto já proporcional.',
    'retangular': 'Citado junto com o quadrado, com a mesma função.',
    'gatinho':
        'Opção de maior personalidade, escolha estilística e não correção de proporção.',
    'aviador': 'Mesma função do gatinho: escolha estilística.',
    'ovalado':
        'Entra por ser o formato mais versátil, não por recomendação direta.',
    'redondo':
        'Sustentação fraca, igual à do ovalado. Listado por completude do ranking.',
  },
  'diamante': {
    'ovalado':
        'Suaviza os ângulos e equilibra as maçãs do rosto salientes, que são a característica do rosto diamante.',
    'gatinho':
        'Valoriza as maçãs do rosto por contraste com a linha ascendente.',
    'retangular':
        'Sustentação divergente: há fonte a favor e fonte contra. Mantido em último e marcado.',
  },
};

const String kRecomendacaoRotuloRosto = 'Formato do rosto';
const String kRecomendacaoRotuloRecomendadas = 'Armações recomendadas';
const String kRecomendacaoRotuloNaoRecomendadas = 'Armações não recomendadas';
const String kRecomendacaoRotuloFechar = 'Fechar';
const String kRecomendacaoRotuloAdvisory = 'Sobre esta recomendação';

/// Rotulo do botao que abre o popup, no `_ResultCard`.
///
/// "completa" e proposital: a recomendacao resumida (formato de rosto e
/// primeira armacao) ja esta no proprio card, e o botao abre o resto. O rotulo
/// NAO promete armacao concreta, modelo nem produto -- nada disso existe, e
/// `recommended_frames` vem vazio por D-67.
const String kRecomendacaoBotaoAbrir = 'Ver recomendação completa';

/// Mostrado no lugar do "porque" quando o servidor manda um formato de armacao
/// que nao tem texto em [kPorQueCombina].
///
/// Isso acontece se a tabela de `visagismo.py` ganhar um formato novo e o app
/// nao for atualizado. O formato continua aparecendo, com a posicao que o
/// servidor deu -- o que NAO acontece e o app inventar um motivo para ele.
const String kRecomendacaoSemTextoParaOFormato =
    'Ainda não há texto escrito para este formato no aplicativo.';

// =============================================================================
// Fim do texto provisorio.
// =============================================================================

/// Rotulo visivel de um formato de ROSTO. Devolve o valor cru quando o
/// formato nao e conhecido -- nunca inventa e nunca cai no vocabulario de
/// armacao.
String rotuloDeRostoVisivel(String faceShape) =>
    _rotuloDeRosto[faceShape] ?? faceShape;

/// Rotulo visivel de um formato de ARMACAO. Mesma regra: valor cru quando
/// desconhecido, e nunca cai no vocabulario de rosto.
String rotuloDeArmacaoVisivel(String formatoArmacao) =>
    _rotuloDeArmacao[formatoArmacao] ?? formatoArmacao;

/// Abre o popup da recomendacao (D-71).
///
/// So deve ser chamada com uma recomendacao utilizavel -- quem checa e o
/// chamador, pelo `temRecomendacaoUtilizavel`.
Future<void> mostrarRecommendationSheet(
  BuildContext context,
  Recommendation recomendacao,
) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.card,
    // O conteudo e longo (principio + ranking de ate 6 + nao recomendados +
    // advisory de 460 caracteres), entao o sheet precisa poder crescer e
    // rolar. Sem `isScrollControlled`, o Flutter limita a metade da tela e o
    // advisory, que e justamente o que D-72 manda mostrar, fica fora de vista.
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (context) => _RecommendationSheet(recomendacao: recomendacao),
  );
}

class _RecommendationSheet extends StatelessWidget {
  final Recommendation recomendacao;

  const _RecommendationSheet({required this.recomendacao});

  /// Formatos de ARMACAO que NAO estao no ranking do servidor.
  ///
  /// Calculado, nao chumbado: os 7 do dataset menos os que vieram. Trabalha
  /// SO com vocabulario de armacao -- o formato de rosto nao entra nesta
  /// conta em momento nenhum.
  List<String> get _naoRecomendados {
    final noRanking = recomendacao.frameRanking.map((e) => e.formato).toSet();
    return kFormatosArmacaoDataset
        .where((formato) => !noRanking.contains(formato))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final rosto = recomendacao.faceShape;
    final ressalvaDoRosto = kRessalvaPorFormatoDeRosto[rosto];
    final textosDoRosto = kPorQueCombina[rosto] ?? const <String, String>{};
    final naoRecomendados = _naoRecomendados;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      builder: (context, scrollController) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: ListView(
          controller: scrollController,
          children: [
            Text(
              kRecomendacaoTituloSheet,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),

            const _BannerRascunho(texto: kRecomendacaoBannerRascunho),
            const SizedBox(height: 16),

            // Formato do ROSTO, em texto. O rotulo diz "rosto" de proposito:
            // o nome sozinho ("Quadrado") e ambiguo, porque existe tambem
            // armacao quadrada, e sao vocabularios diferentes.
            _BlocoRotulado(
              rotulo: kRecomendacaoRotuloRosto,
              child: Text(
                _rotuloDeRosto[rosto] ?? rosto,
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 14),

            Text(
              kRecomendacaoPrincipio,
              style: Theme.of(context).textTheme.bodyMedium,
            ),

            if (ressalvaDoRosto != null) ...[
              const SizedBox(height: 14),
              _BannerRessalva(texto: ressalvaDoRosto),
            ],

            const SizedBox(height: 20),
            const _TituloSecao(texto: kRecomendacaoRotuloRecomendadas),
            const SizedBox(height: 10),

            // O ranking ja vem ordenado por `posicao` do model. O tamanho e o
            // que o servidor mandou: 3 a 6 entradas. Nada aqui assume 7, nem
            // completa a lista, nem corta.
            for (final entrada in recomendacao.frameRanking)
              _ItemArmacao(
                posicao: entrada.posicao,
                nome: _rotuloDeArmacao[entrada.formato] ?? entrada.formato,
                porque: textosDoRosto[entrada.formato] ??
                    kRecomendacaoSemTextoParaOFormato,
              ),

            if (naoRecomendados.isNotEmpty) ...[
              const SizedBox(height: 18),
              const _TituloSecao(texto: kRecomendacaoRotuloNaoRecomendadas),
              const SizedBox(height: 8),
              Text(
                naoRecomendados.map((f) => _rotuloDeArmacao[f] ?? f).join(' · '),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              // Placeholder de D-70. Um texto so, igual para todos: nenhuma
              // fonte afirma que um formato NAO combina, e inventar o motivo
              // por formato violaria D-44.
              const _BannerRascunho(
                texto: kRecomendacaoNaoRecomendadosPlaceholder,
              ),
            ],

            // D-72: o advisory aparece VISIVEL. E para aparecer, nao para
            // esconder.
            if (recomendacao.advisory.trim().isNotEmpty) ...[
              const SizedBox(height: 20),
              _SecaoAdvisory(texto: recomendacao.advisory.trim()),
            ],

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

class _TituloSecao extends StatelessWidget {
  final String texto;

  const _TituloSecao({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Text(
      texto,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w700,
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

/// Uma armacao do ranking: posicao, nome e o porque.
class _ItemArmacao extends StatelessWidget {
  final int posicao;
  final String nome;
  final String porque;

  const _ItemArmacao({
    required this.posicao,
    required this.nome,
    required this.porque,
  });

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A posicao e a do servidor (`posicao` do `frame_ranking`), e nao o
          // indice da lista.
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nome,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(porque, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner de conteudo provisorio. Mesmo papel do banner de rascunho da tela de
/// consentimento: deixar visivel que aquele texto ainda nao foi revisado.
class _BannerRascunho extends StatelessWidget {
  final String texto;

  const _BannerRascunho({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.edit_note_rounded,
              color: AppColors.warning, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ressalva de fragilidade da regra daquele formato de rosto.
class _BannerRessalva extends StatelessWidget {
  final String texto;

  const _BannerRessalva({required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                height: 1.35,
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
