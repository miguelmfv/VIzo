import 'package:face_app/core/network/api_exception.dart';
import 'package:face_app/features/measurements/capture_payload.dart';
import 'package:face_app/data/models/measurement_detail.dart';
import 'package:face_app/data/models/measurement_summary.dart';
import 'package:face_app/data/models/recommendation.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:face_app/features/measurements_detail/measurement_detail_view_model.dart';
import 'package:face_app/features/home/home_screen.dart';
import 'package:face_app/features/home/home_view_model.dart';
import 'package:face_app/features/measurements_detail/measurement_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo implements MeasurementRepository {
  _Repo({this.erro});
  final Object? erro;
  final List<int> apagados = [];

  @override
  Future<void> deleteMeasurement(int id) async {
    apagados.add(id);
    if (erro != null) throw erro!;
  }

  @override
  Future<Measurement> getMeasurementDetail(String c) async => Measurement(
        id: 77, clientCaptureId: c, sessionId: 's', schemaVersion: 2,
        capturedAt: DateTime(2026, 12, 1), createdAt: DateTime(2026, 12, 1),
        yaw: 0, pitch: 0, roll: 0, smilingProbability: 0,
        leftEyeOpenProbability: 0, rightEyeOpenProbability: 0,
        heightToWidthRatio: 1, foreheadToFaceWidthRatio: 1,
        jawToFaceWidthRatio: 1, faceWidthToEyeDistanceRatio: 1,
      );
  @override
  Future<Recommendation?> getRecommendation(String c) async => null;
  @override
  Future<List<MeasurementSummary>> getMeasurements() async => [];
  @override
  Future<void> createMeasurement(CapturePayload p) async {}
}

/// Conta quantas vezes a listagem foi buscada. E o unico jeito de provar que
/// a home recarregou: `load()` nao deixa outro rastro observavel.
class _RepoContador extends _Repo {
  int buscasDaListagem = 0;

  @override
  Future<List<MeasurementSummary>> getMeasurements() async {
    buscasDaListagem++;
    return [
      MeasurementSummary(
        clientCaptureId: 'uuid-um',
        userName: 'Titular',
        capturedAt: DateTime(2026, 12, 1),
      ),
    ];
  }
}

class _RepoQueFalhaUmaVez extends _Repo {
  _RepoQueFalhaUmaVez(this.vaiFalhar);
  final bool Function() vaiFalhar;
  @override
  Future<void> deleteMeasurement(int id) async {
    if (vaiFalhar()) throw const ApiException(ApiFailure.server);
  }
}

void main() {
  test('caminho feliz: manda a PK certa e devolve true', () async {
    final repo = _Repo();
    final vm = MeasurementDetailViewModel(repository: repo, clientCaptureId: 'u');
    await vm.load();
    final notificacoes = <bool>[];
    vm.addListener(() => notificacoes.add(vm.excluindo));
    expect(await vm.excluirMedicao(), isTrue);
    expect(repo.apagados, [77], reason: 'PK do Measurement, nao o uuid');
    expect(notificacoes, [true, false], reason: 'notifica ao entrar e ao sair');
    expect(vm.erroExclusao, isNull);
    expect(vm.excluindo, isFalse);
  });

  test('404 conta como sucesso e nao vira erro na tela', () async {
    final vm = MeasurementDetailViewModel(
        repository: _Repo(erro: const ApiException(ApiFailure.unknown, statusCode: 404)),
        clientCaptureId: 'u');
    await vm.load();
    expect(await vm.excluirMedicao(), isTrue);
    expect(vm.erroExclusao, isNull);
  });

  test('falha de rede: false, mensagem em portugues, nao relanca', () async {
    final vm = MeasurementDetailViewModel(
        repository: _Repo(erro: const ApiException(ApiFailure.noConnection)),
        clientCaptureId: 'u');
    await vm.load();
    expect(await vm.excluirMedicao(), isFalse);
    expect(vm.erroExclusao, 'Sem conexão com o servidor. Verifique sua internet.');
    expect(vm.excluindo, isFalse, reason: 'o finally solta o estado mesmo na falha');
  });

  test('o MESMO vm: erro da 1a tentativa e limpo na 2a, que da certo', () async {
    // Repo que falha SO na primeira chamada. Sem isso o teste criava um vm
    // novo e nao provava limpeza nenhuma.
    var primeira = true;
    final repo = _RepoQueFalhaUmaVez(() => primeira ? (primeira = false) || true : false);
    final vm = MeasurementDetailViewModel(repository: repo, clientCaptureId: 'u');
    await vm.load();
    expect(await vm.excluirMedicao(), isFalse);
    expect(vm.erroExclusao, isNotNull, reason: 'a 1a tentativa deixou erro');
    expect(await vm.excluirMedicao(), isTrue);
    expect(vm.erroExclusao, isNull, reason: 'a 2a tentativa limpou o erro velho');
  });

  test('sem medicao carregada: false com mensagem, sem estourar null', () async {
    final vm = MeasurementDetailViewModel(repository: _Repo(), clientCaptureId: 'u');
    expect(await vm.excluirMedicao(), isFalse);
    // A mensagem ESPECIFICA, nao so "nao nula": sem a guarda, o `catch`
    // generico tambem devolveria false, mas com o texto errado.
    expect(vm.erroExclusao, 'A medição ainda não foi carregada. Tente novamente.');
  });

  // ---------------------------------------------------------------------
  // O LADO DA HOME. Metade minha do contrato: o Vitral da o `pop(true)` no
  // detalhe, eu recebo e recarrego. Estes dois testes simulam o `pop` dele
  // direto pelo Navigator, para nao dependerem da UI que ele ainda esta
  // escrevendo -- e para continuarem valendo se ele mudar o botao de lugar.
  // ---------------------------------------------------------------------

  Future<_RepoContador> abrirDetalhe(WidgetTester tester) async {
    final repo = _RepoContador();
    final vm = HomeViewModel(repository: repo);
    await vm.load();
    expect(repo.buscasDaListagem, 1, reason: 'a carga inicial');

    await tester.pumpWidget(MaterialApp(home: HomeScreen(viewModel: vm)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Captura 1 · última'));
    await tester.pumpAndSettle();
    expect(find.byType(MeasurementDetailScreen), findsOneWidget);
    return repo;
  }

  testWidgets('a home RECARREGA quando o detalhe devolve true', (tester) async {
    final repo = await abrirDetalhe(tester);

    // Exatamente o que a tela do Vitral faz ao apagar.
    Navigator.of(tester.element(find.byType(MeasurementDetailScreen)))
        .pop(true);
    await tester.pumpAndSettle();

    expect(repo.buscasDaListagem, 2,
        reason: 'sem o await e o <bool> no push, este numero fica em 1');
  });

  testWidgets('a home NAO recarrega no voltar normal (pop sem valor)',
      (tester) async {
    final repo = await abrirDetalhe(tester);

    // Botao de voltar: `pop` sem valor devolve null, nao false. Se o codigo
    // testasse `if (apagou!)` ou `if (apagou ?? true)`, isto recarregaria.
    Navigator.of(tester.element(find.byType(MeasurementDetailScreen))).pop();
    await tester.pumpAndSettle();

    expect(repo.buscasDaListagem, 1, reason: 'voltar nao e apagar');
  });

  test('MOCK: a medicao apagada some da listagem e o detalhe vira 404', () async {
    final mock = MockMeasurementRepository();
    final antes = await mock.getMeasurements();
    final alvo = antes.first.clientCaptureId;
    final detalhe = await mock.getMeasurementDetail(alvo);
    await mock.deleteMeasurement(detalhe.id);
    final depois = await mock.getMeasurements();
    expect(depois.length, antes.length - 1);
    expect(depois.any((m) => m.clientCaptureId == alvo), isFalse);
    expect(() => mock.getMeasurementDetail(alvo), throwsA(isA<ApiException>()));
    expect(() => mock.deleteMeasurement(detalhe.id), throwsA(
        predicate((e) => e is ApiException && e.statusCode == 404)),
        reason: 'apagar de novo = 404, igual ao servidor');
  });
}
