// test/recommendation_test.dart
//
// Prova dos caminhos que a captura de tela NAO consegue provar.
//
// Por que este arquivo existe: os quatro caminhos de D-75 produzem a MESMA
// tela (placeholder nos dois campos e botao ausente), entao duas capturas de
// casos diferentes saem praticamente identicas e nao distinguem qual caminho
// foi exercitado. A captura prova o DESENHO do estado degradado; este teste
// prova QUE CADA ENTRADA cai nele.
//
// Tambem fixa o que nao pode regredir em silencio: o tamanho variavel do
// ranking, a ordenacao por `posicao` e o complemento dos nao recomendados.

import 'package:flutter_test/flutter_test.dart';

import 'package:face_app/core/network/api_exception.dart';
import 'package:face_app/data/models/measurement_detail.dart';
import 'package:face_app/data/models/measurement_summary.dart';
import 'package:face_app/data/models/recommendation.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:face_app/features/measurements/capture_payload.dart';
import 'package:face_app/features/measurements_detail/measurement_detail_view_model.dart';
import 'package:face_app/features/measurements_detail/widgets/recommendation_sheet.dart';

/// Repositorio controlado: a medicao sempre funciona, e a recomendacao faz o
/// que o teste mandar. A medicao precisa funcionar para que o teste isole o
/// comportamento da recomendacao.
class _RepoDeTeste implements MeasurementRepository {
  _RepoDeTeste({this.recomendacao, this.erro});

  final Recommendation? recomendacao;
  final Object? erro;

  @override
  Future<Recommendation?> getRecommendation(String clientCaptureId) async {
    if (erro != null) throw erro!;
    return recomendacao;
  }

  @override
  Future<Measurement> getMeasurementDetail(String clientCaptureId) async {
    return Measurement(
      id: 1,
      clientCaptureId: clientCaptureId,
      sessionId: 's',
      schemaVersion: 2,
      capturedAt: DateTime(2026, 11, 21),
      createdAt: DateTime(2026, 11, 21),
      yaw: 0,
      pitch: 0,
      roll: 0,
      smilingProbability: 0,
      leftEyeOpenProbability: 0,
      rightEyeOpenProbability: 0,
      heightToWidthRatio: 1,
      foreheadToFaceWidthRatio: 1,
      jawToFaceWidthRatio: 1,
      faceWidthToEyeDistanceRatio: 1,
      landmarks: const {},
      contours: const {},
    );
  }

  @override
  Future<List<MeasurementSummary>> getMeasurements() async => [];

  @override
  Future<void> createMeasurement(CapturePayload payload) async {}
}

Map<String, dynamic> _json({
  String faceShape = 'quadrado',
  List<dynamic>? ranking,
  String advisory = 'aviso',
}) {
  return {
    'recommendation_uuid': 'u',
    'created_at': '2026-11-21T01:00:00Z',
    'face_shape': faceShape,
    'frame_ranking': ranking ??
        [
          {'posicao': 1, 'formato': 'redondo'},
          {'posicao': 2, 'formato': 'ovalado'},
          {'posicao': 3, 'formato': 'aviador'},
          {'posicao': 4, 'formato': 'gatinho'},
        ],
    'advisory': advisory,
    'rules_version': null,
    'recommended_format': {'id': 3, 'name': 'redondo'},
    'recommended_frames': <dynamic>[],
  };
}

Future<MeasurementDetailViewModel> _carregar(_RepoDeTeste repo) async {
  final vm = MeasurementDetailViewModel(
    repository: repo,
    clientCaptureId: 'uuid-qualquer',
  );
  await vm.load();
  return vm;
}

void main() {
  group('D-75: os quatro caminhos caem todos em recommendation == null', () {
    test('1. nao existe Recommendation', () async {
      final vm = await _carregar(_RepoDeTeste(recomendacao: null));
      expect(vm.status, MeasurementDetailStatus.loaded);
      expect(vm.recommendation, isNull);
      expect(vm.temRecomendacao, isFalse);
      // A medicao continua carregada: a falta de recomendacao NAO derruba a
      // tela nem vira mensagem de erro.
      expect(vm.measurement, isNotNull);
      expect(vm.errorMessage, isNull);
    });

    test('2. a busca falha com 500 (o que o backend faz hoje)', () async {
      final vm = await _carregar(_RepoDeTeste(
        erro: const ApiException(ApiFailure.server, statusCode: 500),
      ));
      expect(vm.status, MeasurementDetailStatus.loaded);
      expect(vm.recommendation, isNull);
      // Degrada EM SILENCIO: nada de erro vermelho por causa de um extra.
      expect(vm.errorMessage, isNull);
      expect(vm.measurement, isNotNull);
    });

    test('3. existe, mas com face_shape e ranking vazios', () async {
      final vm = await _carregar(_RepoDeTeste(
        recomendacao: Recommendation.fromJson(
          _json(faceShape: '', ranking: <dynamic>[]),
        ),
      ));
      expect(vm.recommendation, isNull);
    });

    test('3b. existe, com face_shape mas SEM ranking', () async {
      final vm = await _carregar(_RepoDeTeste(
        recomendacao:
            Recommendation.fromJson(_json(ranking: <dynamic>[])),
      ));
      expect(vm.recommendation, isNull);
    });

    test('3c. existe, com ranking mas SEM face_shape', () async {
      final vm = await _carregar(_RepoDeTeste(
        recomendacao: Recommendation.fromJson(_json(faceShape: '')),
      ));
      expect(vm.recommendation, isNull);
    });

    test('4. erro inesperado, nao ApiException', () async {
      final vm = await _carregar(_RepoDeTeste(erro: StateError('qualquer')));
      expect(vm.recommendation, isNull);
      expect(vm.measurement, isNotNull);
    });

    test('caso bom: recomendacao utilizavel chega inteira', () async {
      final vm = await _carregar(
        _RepoDeTeste(recomendacao: Recommendation.fromJson(_json())),
      );
      expect(vm.recommendation, isNotNull);
      expect(vm.recommendation!.faceShape, 'quadrado');
      expect(vm.recommendation!.frameRanking.length, 4);
    });
  });

  group('parser', () {
    test('ordena pela posicao do servidor, nao pela ordem de chegada', () {
      final r = Recommendation.fromJson(_json(
        faceShape: 'redondo',
        ranking: [
          {'posicao': 3, 'formato': 'gatinho'},
          {'posicao': 1, 'formato': 'retangular'},
          {'posicao': 4, 'formato': 'ovalado'},
          {'posicao': 2, 'formato': 'quadrado'},
        ],
      ));
      expect(
        r.frameRanking.map((e) => e.formato).toList(),
        ['retangular', 'quadrado', 'gatinho', 'ovalado'],
      );
    });

    test('aceita ranking de tamanho 3 e de tamanho 6, sem assumir 7', () {
      final tres = Recommendation.fromJson(_json(
        faceShape: 'diamante',
        ranking: [
          {'posicao': 1, 'formato': 'ovalado'},
          {'posicao': 2, 'formato': 'gatinho'},
          {'posicao': 3, 'formato': 'retangular'},
        ],
      ));
      expect(tres.frameRanking.length, 3);

      final seis = Recommendation.fromJson(_json(
        faceShape: 'oval',
        ranking: [
          {'posicao': 1, 'formato': 'quadrado'},
          {'posicao': 2, 'formato': 'retangular'},
          {'posicao': 3, 'formato': 'gatinho'},
          {'posicao': 4, 'formato': 'aviador'},
          {'posicao': 5, 'formato': 'ovalado'},
          {'posicao': 6, 'formato': 'redondo'},
        ],
      ));
      expect(seis.frameRanking.length, 6);
    });

    test('descarta entrada malformada sem derrubar o resto', () {
      final r = Recommendation.fromJson(_json(ranking: [
        {'posicao': 1, 'formato': 'redondo'},
        {'posicao': 2}, // sem formato
        'nao e mapa',
        {'posicao': 3, 'formato': ''},
        {'formato': 'gatinho'}, // sem posicao: usa a da lista
      ]));
      expect(r.frameRanking.map((e) => e.formato).toList(),
          ['redondo', 'gatinho']);
    });

    test('rules_version nulo e recommended_frames vazio nao quebram', () {
      final r = Recommendation.fromJson(_json());
      expect(r.rulesVersion, isNull);
      expect(r.advisory, 'aviso');
    });

    test('normaliza caixa e espaco do face_shape', () {
      final r = Recommendation.fromJson(_json(faceShape: '  Quadrado '));
      expect(r.faceShape, 'quadrado');
      // E a chave normalizada tem de achar os textos chumbados.
      expect(kPorQueCombina[r.faceShape], isNotNull);
    });
  });

  group('textos e vocabularios', () {
    test('todo formato do ranking de cada rosto tem texto escrito', () {
      // Se a tabela de visagismo ganhar formato novo, isto falha e avisa --
      // em vez de o app mostrar o formato sem o porque.
      const rankings = {
        'quadrado': ['redondo', 'ovalado', 'aviador', 'gatinho'],
        'redondo': ['retangular', 'quadrado', 'gatinho', 'ovalado'],
        'oval': [
          'quadrado',
          'retangular',
          'gatinho',
          'aviador',
          'ovalado',
          'redondo'
        ],
        'diamante': ['ovalado', 'gatinho', 'retangular'],
      };
      rankings.forEach((rosto, armacoes) {
        final textos = kPorQueCombina[rosto];
        expect(textos, isNotNull, reason: 'sem textos para o rosto $rosto');
        for (final armacao in armacoes) {
          expect(textos![armacao], isNotNull,
              reason: 'sem texto para $rosto -> $armacao');
          expect(textos[armacao]!.trim(), isNotEmpty);
        }
      });
    });

    test('nenhum texto vaza o aparato metodologico (F1/F2/F3)', () {
      // D-74: a tela leva a frase de consumo, nao a justificativa crua.
      for (final porRosto in kPorQueCombina.values) {
        for (final texto in porRosto.values) {
          expect(texto.contains('F1'), isFalse, reason: texto);
          expect(texto.contains('F2'), isFalse, reason: texto);
          expect(texto.contains('F3'), isFalse, reason: texto);
        }
      }
    });

    test('nenhum paragrafo tem quebra de linha no meio', () {
      // Quebra dentro do literal vira quebra na tela e o texto para de se
      // reajustar a largura do aparelho. Ja aconteceu na tela de
      // consentimento, e o `flutter analyze` passou limpo mesmo assim.
      final todos = <String>[
        kRecomendacaoBannerRascunho,
        kRecomendacaoPrincipio,
        kRecomendacaoNaoRecomendadosPlaceholder,
        kRecomendacaoSemTextoParaOFormato,
        ...kRessalvaPorFormatoDeRosto.values,
        for (final m in kPorQueCombina.values) ...m.values,
      ];
      for (final texto in todos) {
        expect(texto.contains('\n'), isFalse, reason: texto);
      }
    });

    test('o dataset tem 7 formatos de armacao e coracao e um deles', () {
      expect(kFormatosArmacaoDataset.length, 7);
      expect(kFormatosArmacaoDataset, contains('coracao'));
      // `coracao` nunca tem texto positivo, porque nunca entra em ranking.
      for (final porRosto in kPorQueCombina.values) {
        expect(porRosto.containsKey('coracao'), isFalse);
      }
    });

    test('os dois vocabularios nao se misturam nos rotulos', () {
      // `quadrado` e `redondo` existem nos dois, e os rotulos sao
      // DIFERENTES de proposito: rosto no masculino, armacao no feminino.
      expect(rotuloDeRostoVisivel('quadrado'), 'Quadrado');
      expect(rotuloDeArmacaoVisivel('quadrado'), 'Quadrada');
      expect(rotuloDeRostoVisivel('redondo'), 'Redondo');
      expect(rotuloDeArmacaoVisivel('redondo'), 'Redonda');
      // Formato desconhecido volta cru, sem cair no outro vocabulario.
      expect(rotuloDeRostoVisivel('ovalado'), 'ovalado');
      expect(rotuloDeRostoVisivel('inexistente'), 'inexistente');
    });

    test('o complemento dos nao recomendados bate com a tabela', () {
      // Mesma conta que a tela faz: os 7 menos o ranking do servidor.
      List<String> complemento(List<String> ranking) =>
          kFormatosArmacaoDataset.where((f) => !ranking.contains(f)).toList();

      expect(complemento(['redondo', 'ovalado', 'aviador', 'gatinho']),
          ['quadrado', 'retangular', 'coracao']);
      expect(complemento(['retangular', 'quadrado', 'gatinho', 'ovalado']),
          ['redondo', 'aviador', 'coracao']);
      expect(
          complemento([
            'quadrado',
            'retangular',
            'gatinho',
            'aviador',
            'ovalado',
            'redondo'
          ]),
          ['coracao']);
      expect(complemento(['ovalado', 'gatinho', 'retangular']),
          ['quadrado', 'redondo', 'aviador', 'coracao']);
    });
  });
}
