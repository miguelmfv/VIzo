// lib/data/models/recommendation.dart
//
// A `Recommendation` como o backend a devolve em
// GET /api/v1/recommendation-measurement/?uuid=<client_capture_id>.
//
// POR QUE ESTE MODEL EXISTE SEPARADO DE `MeasurementDetail`:
// `measurement_detail.dart` tem uma classe `MeasurementDetail` que também
// descreve uma Recommendation, mas descreve a de ANTES dos campos de D-58..
// D-63: ela exige `recommended_format` não nulo e não conhece `face_shape`,
// `frame_ranking` nem `advisory`. Ela não é usada por ninguém hoje. Deixei-a
// intacta em vez de alterá-la, porque mudá-la é mexer num model que a tela de
// histórico já citou e abandonou — e o que esta tarefa precisa é de um model
// que case campo a campo com o serializer da branch
// `feature/recomendacao-no-measurement`.
//
// DOIS VOCABULÁRIOS DIFERENTES, E ISTO NÃO É DETALHE DE NOME:
//   - `faceShape`     é formato de ROSTO    — um de 4: diamante, oval,
//                                             quadrado, redondo.
//   - `frameRanking`  é formato de ARMAÇÃO  — um de 7: quadrado, retangular,
//                                             redondo, ovalado, gatinho,
//                                             aviador, coracao.
// `quadrado` e `redondo` existem nos DOIS vocabulários com significados
// diferentes. Um `faceShape == "redondo"` não tem relação nenhuma com a
// armação `redondo`. Nunca procure um na lista do outro.

/// Uma entrada do ranking de formatos de ARMAÇÃO: `{"posicao", "formato"}`.
class FrameRankingEntry {
  /// Posição no ranking, começando em 1.
  final int posicao;

  /// Nome do formato de ARMAÇÃO. Nunca é formato de rosto.
  final String formato;

  const FrameRankingEntry({required this.posicao, required this.formato});

  /// Parse defensivo de uma entrada do ranking.
  ///
  /// `frame_ranking` é um `JSONField` no backend, sem validação da forma
  /// interna, então uma entrada malformada é possível. Uma entrada ruim é
  /// descartada (devolve `null`) em vez de derrubar a tela inteira — o mesmo
  /// critério que `FaceContourPoint.tryParse` já usa neste projeto.
  ///
  /// `posicaoDeReserva` é usada quando `posicao` não vem ou não é número: a
  /// ordem da própria lista é o melhor palpite disponível, e é melhor que
  /// descartar uma recomendação válida por um campo de ordenação ruim.
  static FrameRankingEntry? tryParse(Object? raw, {required int posicaoDeReserva}) {
    if (raw is! Map) return null;

    final formato = raw['formato'];
    if (formato is! String) return null;
    final nome = formato.trim().toLowerCase();
    if (nome.isEmpty) return null;

    final posicao = raw['posicao'];
    return FrameRankingEntry(
      posicao: posicao is num && posicao.isFinite
          ? posicao.toInt()
          : posicaoDeReserva,
      formato: nome,
    );
  }
}

class Recommendation {
  final String recommendationUuid;
  final DateTime? createdAt;

  /// Formato de ROSTO estimado. Pode vir VAZIO: no backend é
  /// `CharField(blank=True, default="")`, e fica em branco nas Recommendation
  /// criadas por um caminho que não seja o recomendador — há duas assim no
  /// banco real. Ver [temRecomendacaoUtilizavel].
  final String faceShape;

  /// Ranking de formatos de ARMAÇÃO, já ordenado por `posicao`.
  ///
  /// TAMANHO VARIÁVEL, de 3 a 6 entradas conforme o formato de rosto. Não
  /// assuma 7 nem tamanho fixo. Pode vir VAZIO (`JSONField(default=list)`).
  /// `coracao` nunca aparece aqui, porque nenhuma fonte o recomenda.
  final List<FrameRankingEntry> frameRanking;

  /// O aviso do backend (D-63): diz que a tabela de visagismo é rascunho não
  /// revisado e que este trabalho não encontrou relação estatisticamente
  /// detectável entre formato de rosto e armação (p = 0,176). Aparece VISÍVEL
  /// na tela por D-72. Pode vir vazio (`default=""`).
  final String advisory;

  /// Versão da tabela de regras. Hoje é sempre `null` (D-68, pendente com o
  /// autor). Modelado como nulo de propósito, não como string vazia.
  final String? rulesVersion;

  /// `recommended_format.name`, o formato de ARMAÇÃO em primeiro lugar.
  ///
  /// É redundante com `frameRanking.first.formato` — o backend grava um a
  /// partir do outro. A tela usa o RANKING, não este campo, porque o ranking
  /// é a fonte da ordem. Fica modelado porque vem no payload.
  final String? recommendedFormatName;

  // `recommended_frames` NÃO é modelado de propósito: vem sempre vazio por
  // D-67, e vai continuar vazio enquanto o vocabulário duplo de `Format` não
  // for unificado. Modelar uma lista que é sempre vazia convida a construir
  // UI em cima dela.

  const Recommendation({
    required this.recommendationUuid,
    required this.createdAt,
    required this.faceShape,
    required this.frameRanking,
    required this.advisory,
    required this.rulesVersion,
    required this.recommendedFormatName,
  });

  /// Há recomendação de verdade para mostrar?
  ///
  /// Uma Recommendation pode EXISTIR e não ter conteúdo utilizável: tanto
  /// `face_shape` quanto `frame_ranking` têm default vazio no banco, e duas
  /// linhas antigas do banco real são exatamente esse caso. Sem formato de
  /// rosto não há texto para escolher, e sem ranking não há armação para
  /// listar. Nesses casos a tela mantém o placeholder e o botão não aparece:
  /// nenhum dado falso, nenhum formato de rosto chutado (D-75).
  bool get temRecomendacaoUtilizavel =>
      faceShape.isNotEmpty && frameRanking.isNotEmpty;

  factory Recommendation.fromJson(Map<String, dynamic> json) {
    final rankingCru = json['frame_ranking'];
    final entradas = <FrameRankingEntry>[];
    if (rankingCru is List) {
      for (var i = 0; i < rankingCru.length; i++) {
        final entrada = FrameRankingEntry.tryParse(
          rankingCru[i],
          posicaoDeReserva: i + 1,
        );
        if (entrada != null) entradas.add(entrada);
      }
      // Ordena pela `posicao` do servidor, não pela ordem de chegada.
      entradas.sort((a, b) => a.posicao.compareTo(b.posicao));
    }

    final formatoCru = json['recommended_format'];
    final nomeDoFormato =
        formatoCru is Map && formatoCru['name'] is String
            ? (formatoCru['name'] as String).trim().toLowerCase()
            : null;

    final criadoEm = json['created_at'];

    return Recommendation(
      recommendationUuid: json['recommendation_uuid'] is String
          ? json['recommendation_uuid'] as String
          : '',
      createdAt: criadoEm is String ? DateTime.tryParse(criadoEm) : null,
      // `trim().toLowerCase()` porque este valor é CHAVE de busca dos textos
      // chumbados, e `choices` no Django não garante a caixa do que já está
      // gravado.
      faceShape: json['face_shape'] is String
          ? (json['face_shape'] as String).trim().toLowerCase()
          : '',
      frameRanking: entradas,
      advisory: json['advisory'] is String ? json['advisory'] as String : '',
      rulesVersion:
          json['rules_version'] is String ? json['rules_version'] as String : null,
      recommendedFormatName: nomeDoFormato,
    );
  }
}
