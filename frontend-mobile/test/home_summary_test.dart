// test/home_summary_test.dart
//
// Prova do par (formato de rosto, formato de armacao) no card do historico.
//
// Por que este arquivo existe: a captura de tela mostra UM card em UM estado,
// e os dois estados que importam -- par completo e placeholder -- saem da
// mesma linha de codigo com dados diferentes. O teste cobre a cadeia inteira:
// JSON do backend -> MeasurementSummary -> HomeScreen -> texto na tela.
//
// O que ele NAO prova: tipografia, cor e quebra de linha em largura de
// aparelho real. Isso continua sendo trabalho de captura de tela.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:face_app/data/models/measurement_detail.dart';
import 'package:face_app/data/models/measurement_summary.dart';
import 'package:face_app/data/models/recommendation.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:face_app/features/home/home_screen.dart';
import 'package:face_app/features/home/home_view_model.dart';
import 'package:face_app/shared/themes/app_theme.dart';
import 'package:face_app/features/measurements/capture_payload.dart';
import 'package:face_app/shared/constants/formato_rotulos.dart';

/// Repositorio que devolve exatamente os resumos que o teste mandar. Os
/// outros metodos nao sao usados por esta tela e falham alto se alguem passar
/// a usa-los sem rever este teste.
class _RepoDeHistorico implements MeasurementRepository {
  _RepoDeHistorico(this.resumos);

  final List<MeasurementSummary> resumos;

  @override
  Future<List<MeasurementSummary>> getMeasurements() async => resumos;

  @override
  Future<Measurement> getMeasurementDetail(String clientCaptureId) async =>
      throw UnimplementedError();

  @override
  Future<Recommendation?> getRecommendation(String clientCaptureId) async =>
      throw UnimplementedError();

  @override
  Future<void> createMeasurement(CapturePayload payload) async =>
      throw UnimplementedError();

  // Stub so para a interface compilar: a exclusao nao e exercitada por este
  // arquivo de teste. Falha alto se alguem passar a usa-la sem rever isto.
  @override
  Future<void> deleteMeasurement(int id) async => throw UnimplementedError();
}

Map<String, dynamic> _jsonDeResumo({
  Object? faceShape = 'oval',
  Object? topFrameFormat = 'redondo',
  bool comOsCampos = true,
}) {
  return {
    'client_capture_id': '0a000000-0000-4000-8000-00000000000a',
    'user_name': 'Usuario Demo',
    'captured_at': '2026-11-21T01:00:00Z',
    if (comOsCampos) 'face_shape': faceShape,
    if (comOsCampos) 'top_frame_format': topFrameFormat,
  };
}

/// Monta a HomeScreen de verdade -- nao o card solto -- para que o teste
/// cubra tambem a ligacao feita em `home_screen.dart`, que e onde os campos
/// do resumo viram parametros do card. Trocar `m.faceShape` por `null` ali
/// passaria pelo `flutter analyze` e seria invisivel num teste so do widget.
Future<void> _abrirHome(
  WidgetTester tester,
  List<MeasurementSummary> resumos,
) async {
  final vm = HomeViewModel(repository: _RepoDeHistorico(resumos));
  await vm.load();

  await tester.pumpWidget(MaterialApp(home: HomeScreen(viewModel: vm)));
  await tester.pumpAndSettle();
}

MeasurementSummary _resumo({String? rosto, String? armacao}) {
  return MeasurementSummary(
    clientCaptureId: 'uuid-$rosto-$armacao',
    userName: 'Usuario Demo',
    capturedAt: DateTime(2026, 11, 21, 14, 32),
    faceShape: rosto,
    topFrameFormat: armacao,
  );
}

void main() {
  group('MeasurementSummary.fromJson le os dois campos novos', () {
    test('par completo chega como veio', () {
      final s = MeasurementSummary.fromJson(_jsonDeResumo());
      expect(s.faceShape, 'oval');
      expect(s.topFrameFormat, 'redondo');
      // Os campos antigos continuam inteiros.
      expect(s.clientCaptureId, '0a000000-0000-4000-8000-00000000000a');
      expect(s.userName, 'Usuario Demo');
    });

    test('campos AUSENTES viram null, e nao quebram o parse', () {
      final s = MeasurementSummary.fromJson(_jsonDeResumo(comOsCampos: false));
      expect(s.faceShape, isNull);
      expect(s.topFrameFormat, isNull);
      expect(s.clientCaptureId, isNotEmpty);
    });

    test('null explicito vira null', () {
      final s = MeasurementSummary.fromJson(
        _jsonDeResumo(faceShape: null, topFrameFormat: null),
      );
      expect(s.faceShape, isNull);
      expect(s.topFrameFormat, isNull);
    });

    test('string em branco e ausencia de valor, nao valor', () {
      // Exibir '' deixaria o card com 'rosto  . armacao ', a frase pela
      // metade -- defeito que o analyze nao pega e a captura so pega se
      // alguem olhar o card certo.
      final vazia = MeasurementSummary.fromJson(
        _jsonDeResumo(faceShape: '', topFrameFormat: '   '),
      );
      expect(vazia.faceShape, isNull);
      expect(vazia.topFrameFormat, isNull);
    });

    test('valor com espaco em volta chega limpo', () {
      final s = MeasurementSummary.fromJson(
        _jsonDeResumo(faceShape: '  oval ', topFrameFormat: ' redondo  '),
      );
      expect(s.faceShape, 'oval');
      expect(s.topFrameFormat, 'redondo');
    });

    test('tipo errado no campo nao derruba a listagem inteira', () {
      // `face_shape` numerico nao deveria acontecer, mas um item malformado
      // nao pode custar a tela: vira placeholder, igual a ausencia.
      final s = MeasurementSummary.fromJson(
        _jsonDeResumo(faceShape: 7, topFrameFormat: const ['redondo']),
      );
      expect(s.faceShape, isNull);
      expect(s.topFrameFormat, isNull);
    });
  });

  group('a home mostra o par, ou o placeholder', () {
    testWidgets('com os dois campos, escreve rosto e armacao', (tester) async {
      await _abrirHome(tester, [_resumo(rosto: 'oval', armacao: 'redondo')]);

      // 'redondo' CRU vira 'redonda': armacao e feminino. Era este o defeito
      // que so apareceu no aparelho -- a tela de detalhe ja escrevia
      // 'Redonda' e o card escrevia 'redondo', mesmo valor, duas grafias.
      expect(find.text('rosto oval · armação redonda'),
          findsOneWidget);
      expect(find.text('rosto oval · armação redondo'),
          findsNothing);
      expect(find.textContaining('a definir'), findsNothing);
    });

    testWidgets('o rotulo entra minusculo, nao capitalizado', (tester) async {
      // A tabela devolve 'Oval' e 'Redonda' porque na tela de detalhe cada
      // um e um campo proprio. No meio da frase do card tem de descer.
      await _abrirHome(tester, [_resumo(rosto: 'oval', armacao: 'redondo')]);

      expect(find.textContaining('Oval'), findsNothing);
      expect(find.textContaining('Redonda'), findsNothing);
    });

    testWidgets('o MESMO valor cru sai diferente nos dois campos',
        (tester) async {
      // `quadrado` existe nos dois vocabularios. Rosto quadrado, armacao
      // quadrada: se alguem trocar um mapa pelo outro, esta linha muda.
      await _abrirHome(
          tester, [_resumo(rosto: 'quadrado', armacao: 'quadrado')]);

      expect(find.text('rosto quadrado · armação quadrada'),
          findsOneWidget);
    });

    testWidgets('formato DESCONHECIDO sai cru, sem quebrar a tela',
        (tester) async {
      // O servidor pode ganhar um formato novo antes do app. O card mostra o
      // que veio, minusculo, em vez de sumir com o dado ou estourar.
      await _abrirHome(
          tester, [_resumo(rosto: 'losangular', armacao: 'hexagonal')]);

      expect(find.text('rosto losangular · armação hexagonal'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('com os dois nulos, cai no placeholder', (tester) async {
      await _abrirHome(tester, [_resumo()]);

      expect(find.text('rosto a definir · armação a definir'),
          findsOneWidget);
    });

    testWidgets('os dois estados convivem na mesma lista', (tester) async {
      // E o caso real do historico: medicao antiga sem recomendacao ao lado
      // de medicao nova com recomendacao.
      await _abrirHome(tester, [
        _resumo(rosto: 'diamante', armacao: 'ovalado'),
        _resumo(),
      ]);

      expect(find.text('rosto diamante · armação ovalada'),
          findsOneWidget);
      expect(find.text('rosto a definir · armação a definir'),
          findsOneWidget);
    });
  });

  group('o contador de capturas', () {
    // Ordem de CAPTURA, nao de exibicao: a lista vem da mais recente para a
    // mais antiga, entao o ULTIMO card da lista e a Captura 1.
    testWidgets('numera de ponta a ponta, do fim para o comeco',
        (tester) async {
      await _abrirHome(tester, [
        _resumo(rosto: 'oval', armacao: 'redondo'),
        _resumo(rosto: 'diamante', armacao: 'ovalado'),
        _resumo(),
      ]);

      expect(find.text('Captura 3 · última'), findsOneWidget);
      expect(find.text('Captura 2 · penúltima'), findsOneWidget);
      expect(find.text('Captura 1'), findsOneWidget);
      // O card do meio NAO leva as duas palavras.
      expect(find.text('Captura 2'), findsNothing);
    });

    testWidgets('lista de 1 item tem ultima e NAO tem penultima',
        (tester) async {
      await _abrirHome(tester, [_resumo(rosto: 'oval', armacao: 'redondo')]);

      expect(find.text('Captura 1 · última'), findsOneWidget);
      expect(find.textContaining('penúltima'), findsNothing);
    });

    testWidgets('lista de 2 itens usa as duas palavras', (tester) async {
      await _abrirHome(tester, [_resumo(), _resumo()]);

      expect(find.text('Captura 2 · última'), findsOneWidget);
      expect(find.text('Captura 1 · penúltima'), findsOneWidget);
    });

    testWidgets('com 12 medicoes o topo e a Captura 12', (tester) async {
      // O caso do aparelho do autor hoje.
      await _abrirHome(
        tester,
        List.generate(12, (_) => _resumo(rosto: 'oval', armacao: 'redondo')),
      );

      expect(find.text('Captura 12 · última'), findsOneWidget);
      expect(find.text('Captura 11 · penúltima'), findsOneWidget);
    });

    testWidgets('o nome do titular saiu do card', (tester) async {
      // Ele se repetia em 100% dos cards: o historico e de um titular so.
      await _abrirHome(tester, [_resumo(rosto: 'oval', armacao: 'redondo')]);

      expect(find.textContaining('Usuario Demo'), findsNothing);
    });

    testWidgets('o contador convive com o par e com o placeholder',
        (tester) async {
      await _abrirHome(tester, [
        _resumo(rosto: 'oval', armacao: 'redondo'),
        _resumo(),
      ]);

      expect(find.text('Captura 2 · última'), findsOneWidget);
      expect(find.text('rosto oval · armação redonda'),
          findsOneWidget);
      expect(find.text('Captura 1 · penúltima'), findsOneWidget);
      expect(find.text('rosto a definir · armação a definir'),
          findsOneWidget);
    });
  });

  group('a ausencia de dado nao pesa mais que o dado', () {
    // Item 5 da proposta do Vitral, aprovado pelo autor. A captura de tela
    // mostra a cor, mas nao PROVA qual token saiu: aqui le-se o style.
    TextStyle estiloDoPar(WidgetTester tester, String texto) =>
        tester.widget<Text>(find.text(texto)).style!;

    testWidgets('com par, a linha usa o tom principal', (tester) async {
      await _abrirHome(tester, [_resumo(rosto: 'oval', armacao: 'redondo')]);

      final estilo = estiloDoPar(
          tester, 'rosto oval · armação redonda');
      expect(estilo.color, AppColors.textPrimary);
      expect(estilo.fontSize, 15);
      expect(estilo.fontWeight, FontWeight.w600);
    });

    testWidgets('sem par, a linha desce de tom MAS mantem corpo e peso',
        (tester) async {
      await _abrirHome(tester, [_resumo()]);

      final estilo = estiloDoPar(
          tester, 'rosto a definir · armação a definir');
      expect(estilo.color, AppColors.textSecondary);
      // Tamanho e peso IGUAIS ao caso com dado: so o tom muda.
      expect(estilo.fontSize, 15);
      expect(estilo.fontWeight, FontWeight.w600);
    });
  });

  group('as fixtures do mock batem com as de recomendacao', () {
    // O historico do mock e o indice da verificacao manual: tocar no card
    // 'rosto oval' tem de abrir a recomendacao de rosto oval. Se o card
    // dissesse uma coisa e a tela de detalhe outra, a propria verificacao
    // passaria a mentir.
    const rostosDoDataset = ['oval', 'quadrado', 'redondo', 'diamante'];

    test('cada resumo com par concorda com a recomendacao daquele uuid',
        () async {
      final repo = MockMeasurementRepository();
      final resumos = await repo.getMeasurements();

      var comPar = 0;
      for (final s in resumos) {
        if (s.faceShape == null && s.topFrameFormat == null) continue;
        comPar++;

        final r = await repo.getRecommendation(s.clientCaptureId);
        expect(r, isNotNull, reason: 'resumo com par e sem recomendacao');
        expect(s.faceShape, r!.faceShape);
        // `topFrameFormat` e o primeiro colocado do ranking ORDENADO por
        // `posicao` -- a mesma regra do MeasurementListSerializer.
        expect(s.topFrameFormat, r.frameRanking.first.formato);
      }

      expect(comPar, 4, reason: 'sao 4 fixtures com recomendacao utilizavel');
    });

    test('recomendacao vazia e erro 500 ficam com os dois nulos', () async {
      final repo = MockMeasurementRepository();
      final resumos = await repo.getMeasurements();

      final semPar = resumos
          .where((s) => s.faceShape == null && s.topFrameFormat == null)
          .toList();
      expect(semPar.length, 2);
      // Tudo ou nada: nenhum resumo pode sair com metade do par.
      for (final s in resumos) {
        expect(s.faceShape == null, s.topFrameFormat == null,
            reason: 'meio par em ${s.userName}');
      }
    });

    test('os dois vocabularios nao trocam de lugar', () async {
      // Protege contra o erro mais facil de cometer aqui: inverter os dois
      // campos. 'quadrado' e 'redondo' existem nos dois vocabularios, entao
      // uma troca passaria despercebida em metade dos casos.
      final repo = MockMeasurementRepository();
      for (final s in await repo.getMeasurements()) {
        if (s.faceShape == null) continue;
        expect(rostosDoDataset, contains(s.faceShape));
        expect(kFormatosArmacaoDataset, contains(s.topFrameFormat));
      }
    });

    test('o modelo guarda o valor CRU; o rotulo e so da tela', () async {
      // Se o rotulo entrasse no model, ele viajaria para a comparacao com a
      // recomendacao e para qualquer envio futuro. A traducao mora no widget,
      // e aqui embaixo o valor tem de continuar como o servidor mandou.
      final repo = MockMeasurementRepository();

      for (final s in await repo.getMeasurements()) {
        if (s.faceShape == null) continue;
        expect(s.faceShape, isNot(rotuloDeRostoVisivel(s.faceShape!)));
        expect(s.topFrameFormat,
            isNot(rotuloDeArmacaoVisivel(s.topFrameFormat!)));
      }
    });
  });
}
