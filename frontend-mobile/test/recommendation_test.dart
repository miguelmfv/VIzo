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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:face_app/core/network/api_exception.dart';
import 'package:face_app/data/models/measurement_detail.dart';
import 'package:face_app/data/models/measurement_summary.dart';
import 'package:face_app/data/models/recommendation.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:face_app/features/measurements/capture_payload.dart';
import 'package:face_app/features/measurements_detail/measurement_detail_view_model.dart';
import 'package:face_app/features/measurements_detail/widgets/recommendation_sheet.dart';
import 'package:face_app/shared/constants/formato_rotulos.dart';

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

  // Stub so para a interface compilar: a exclusao nao e exercitada por este
  // arquivo de teste. Falha alto se alguem passar a usa-la sem rever isto.
  @override
  Future<void> deleteMeasurement(int id) async => throw UnimplementedError();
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

/// Abre o sheet de verdade, pelo mesmo ponto de entrada que a tela usa.
///
/// A tela de teste e alta de proposito: o sheet rola, e um widget que nao foi
/// construido nao e encontravel -- um teste que "nao acha" por estar fora da
/// viewport mentiria.
Future<void> _abrirSheet(
  WidgetTester tester,
  Recommendation recomendacao, {
  String? textoDoAutor,
}) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => textoDoAutor == null
                ? mostrarRecommendationSheet(context, recomendacao)
                : mostrarRecommendationSheet(context, recomendacao,
                    textoDoAutor: textoDoAutor),
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  ));

  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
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
    });
  });

  group('textos e vocabularios', () {
    test('o texto do autor nao vaza o aparato metodologico (D-74)', () {
      // PROTECAO RESTAURADA. Ela existia sobre `kPorQueCombina` e caiu junto
      // com aquela tabela; o aparato nao sumiu do projeto, so mudou de lugar
      // o risco. `F1`, `F2` e `F3` sao os identificadores de fonte de
      // `visagismo.py` -- dizem qual fonte contradiz qual, e isso e material
      // da monografia, nao da tela.
      //
      // Este e o unico texto do sheet que ainda vai ser escrito, entao e o
      // unico lugar onde D-74 ainda pode ser violada. Hoje passa trivialmente
      // com a constante vazia; vale no dia em que o autor colar o paragrafo.
      for (final marca in ['F1', 'F2', 'F3']) {
        expect(kRecomendacaoTextoDoAutor.contains(marca), isFalse,
            reason: 'o texto do autor cita $marca: '
                'e aparato metodologico, nao texto de tela');
      }
    });

    test('nenhum texto do sheet tem quebra de linha no meio', () {
      // Quebra dentro do literal vira quebra na tela e o texto para de se
      // reajustar a largura do aparelho. Ja aconteceu na tela de
      // consentimento, e o `flutter analyze` passou limpo mesmo assim.
      //
      // Sobrou pouco texto aqui, mas o que esta guardado de verdade e
      // `kRecomendacaoTextoDoAutor`: e ali que entra o paragrafo longo do
      // autor, que e onde este defeito reaparece.
      final todos = <String>[
        kRecomendacaoTituloSheet,
        kRecomendacaoRotuloRosto,
        kRecomendacaoRotuloFechar,
        kRecomendacaoRotuloAdvisory,
        kRecomendacaoBotaoAbrir,
        kRecomendacaoTextoDoAutor,
      ];
      for (final texto in todos) {
        expect(texto.contains('\n'), isFalse, reason: texto);
      }
    });

    test('o dataset tem 7 formatos de armacao e coracao e um deles', () {
      expect(kFormatosArmacaoDataset.length, 7);
      expect(kFormatosArmacaoDataset, contains('coracao'));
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

  });
  group('o sheet enxuto: so ranking, espaco do autor e advisory', () {
    testWidgets('o ranking mostra posicao e nome, e mais nada', (tester) async {
      await _abrirSheet(tester, Recommendation.fromJson(_json()));

      for (final posicao in ['1', '2', '3', '4']) {
        expect(find.text(posicao), findsOneWidget);
      }
      for (final nome in ['Redonda', 'Ovalada', 'Aviador', 'Gatinho']) {
        expect(find.text(nome), findsOneWidget);
      }

      // O que o autor mandou tirar nao pode estar na tela.
      expect(find.textContaining('RASCUNHO'), findsNothing);
      expect(find.textContaining('contraste geométrico'), findsNothing);
      expect(find.textContaining('Suaviza a mandíbula'), findsNothing);
      expect(find.textContaining('Armações recomendadas'), findsNothing);
      expect(find.textContaining('Armações não recomendadas'), findsNothing);
      expect(find.textContaining('não estão entre os recomendados'),
          findsNothing);
      expect(find.textContaining('Ainda não há texto escrito'), findsNothing);
    });

    testWidgets('o rosto e o fechar continuam na tela', (tester) async {
      await _abrirSheet(tester, Recommendation.fromJson(_json()));

      // Pela constante, e nao pelo literal: foi um literal chumbado aqui que
      // deixou este teste vermelho sem ninguem notar quando o titulo mudou em
      // 4ee728d, de 'Sua recomendacao' para o texto de hoje.
      expect(find.text(kRecomendacaoTituloSheet), findsOneWidget);
      expect(find.text(kRecomendacaoRotuloRosto), findsOneWidget);
      expect(find.text('Quadrado'), findsOneWidget);
      expect(find.text('Fechar'), findsOneWidget);
    });

    testWidgets('a posicao e a do SERVIDOR, nao o indice da lista',
        (tester) async {
      // Ranking fora de ordem e com posicoes que nao comecam em 1 nem sao
      // continuas. Numerar pelo indice mostraria 1, 2, 3.
      await _abrirSheet(
        tester,
        Recommendation.fromJson(_json(ranking: [
          {'posicao': 9, 'formato': 'gatinho'},
          {'posicao': 2, 'formato': 'redondo'},
          {'posicao': 5, 'formato': 'aviador'},
        ])),
      );

      expect(find.text('2'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      expect(find.text('3'), findsNothing);
    });

    testWidgets('rosto diamante NAO mostra mais a ressalva', (tester) async {
      await _abrirSheet(
        tester,
        Recommendation.fromJson(_json(faceShape: 'diamante', ranking: [
          {'posicao': 1, 'formato': 'ovalado'},
          {'posicao': 2, 'formato': 'gatinho'},
          {'posicao': 3, 'formato': 'retangular'},
        ])),
      );

      expect(find.text('Diamante'), findsOneWidget);
      expect(find.textContaining('mais frágil'), findsNothing);
      expect(find.textContaining('prioridade de revisão'), findsNothing);
    });

    testWidgets('o espaco do autor VAZIO nao renderiza bloco nenhum',
        (tester) async {
      // Sem passar o parametro: vale a constante, que e o estado de hoje.
      await _abrirSheet(tester, Recommendation.fromJson(_json()));

      expect(kRecomendacaoTextoDoAutor, isEmpty,
          reason: 'a constante nao pode sair com texto de exemplo chumbado');
      expect(find.byKey(const Key('texto-do-autor')), findsNothing);
    });

    testWidgets('o espaco do autor PREENCHIDO entra entre ranking e advisory',
        (tester) async {
      const texto = 'Texto definitivo do autor, so neste teste.';
      await _abrirSheet(tester, Recommendation.fromJson(_json()),
          textoDoAutor: texto);

      final bloco = find.byKey(const Key('texto-do-autor'));
      expect(bloco, findsOneWidget);
      expect(find.text(texto), findsOneWidget);

      // Ordem provada por posicao na tela, nao por ordem de declaracao.
      final yAutor = tester.getTopLeft(bloco).dy;
      expect(yAutor, greaterThan(tester.getTopLeft(find.text('Gatinho')).dy));
      // A ancora de baixo e o ROTULO da caixa de aviso. Era o texto 'aviso'
      // do fixture, que saiu da tela em 4ee728d junto com o advisory do
      // servidor; o rotulo continua la e e o que delimita o bloco.
      expect(yAutor,
          lessThan(tester.getTopLeft(find.text(kRecomendacaoRotuloAdvisory)).dy));
    });

    testWidgets('a caixa de aviso traz o texto fixo do app, nao o do servidor',
        (tester) async {
      // Mudanca de comportamento em 4ee728d: o bloco que renderizava
      // `recomendacao.advisory` foi comentado em recommendation_sheet.dart e a
      // caixa passou a mostrar um texto fixo, escrito pelo autor. O campo do
      // servidor continua chegando na resposta e sendo guardado no modelo --
      // so nao vai mais para a tela.
      //
      // Este teste existe para que a volta do advisory do servidor seja uma
      // decisao, e nao um efeito colateral: se alguem descomentar aquele
      // bloco, a ultima asercao quebra.
      await _abrirSheet(
        tester,
        Recommendation.fromJson(
          _json(advisory: '  Aviso do servidor, sem reescrita.  '),
        ),
      );

      expect(find.text(kRecomendacaoRotuloAdvisory), findsOneWidget);
      expect(find.textContaining('dois algoritmos de classificação'),
          findsOneWidget);
      expect(find.textContaining('Aviso do servidor'), findsNothing);
    });
  });
}
