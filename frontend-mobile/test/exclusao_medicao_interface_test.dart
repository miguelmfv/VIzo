// test/exclusao_medicao_interface_test.dart
//
// A INTERFACE da exclusão: o diálogo de confirmação, os estados da lixeira no
// header e o que a tela faz depois que o ViewModel responde.
//
// Arquivo separado de propósito. `test/exclusao_medicao_test.dart` é do
// Prisma e cobre o ViewModel, o repositório e o lado da home; aqui nada é
// testado pelo ViewModel direto — tudo passa pela tela montada, porque o que
// estes testes têm de provar é justamente o que análise estática não pega:
// que o botão não existe quando não pode ser tocado.

import 'dart:async';

import 'package:face_app/core/network/api_exception.dart';
import 'package:face_app/data/models/measurement_detail.dart';
import 'package:face_app/data/models/measurement_summary.dart';
import 'package:face_app/data/models/recommendation.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:face_app/features/measurements/capture_payload.dart';
import 'package:face_app/features/measurements_detail/measurement_detail_screen.dart';
import 'package:face_app/features/measurements_detail/widgets/delete_measurement_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Repositório de teste. `deleteMeasurement` só completa quando o teste
/// mandar, que é o único jeito de observar a tela COM o DELETE no ar — o
/// estado `excluindo` é instantâneo demais para ser visto de outro jeito.
class _Repo implements MeasurementRepository {
  _Repo({this.falhaNoDetalhe});

  /// Quando não é nulo, `getMeasurementDetail` lança: a tela fica em `error`
  /// e `measurement` continua nulo.
  final Object? falhaNoDetalhe;

  /// Quantas vezes o DELETE foi efetivamente pedido. É o número que prova a
  /// trava do toque duplo.
  int chamadasDeDelete = 0;

  /// Segura o DELETE em voo. O teste resolve quando quiser.
  Completer<void>? deleteEmVoo;

  @override
  Future<void> deleteMeasurement(int id) async {
    chamadasDeDelete++;
    final espera = deleteEmVoo;
    if (espera != null) await espera.future;
  }

  @override
  Future<Measurement> getMeasurementDetail(String clientCaptureId) async {
    final falha = falhaNoDetalhe;
    if (falha != null) throw falha;
    return Measurement(
      id: 77,
      clientCaptureId: clientCaptureId,
      sessionId: 's',
      schemaVersion: 2,
      capturedAt: DateTime(2026, 12, 1),
      createdAt: DateTime(2026, 12, 1),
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
    );
  }

  @override
  Future<Recommendation?> getRecommendation(String c) async => null;

  @override
  Future<List<MeasurementSummary>> getMeasurements() async => [];

  @override
  Future<void> createMeasurement(CapturePayload p) async {}
}

/// Falha SEMPRE no DELETE, para o caminho de erro.
class _RepoQueFalha extends _Repo {
  @override
  Future<void> deleteMeasurement(int id) async {
    chamadasDeDelete++;
    throw const ApiException(ApiFailure.noConnection);
  }
}

final _lixeira = find.widgetWithIcon(IconButton, Icons.delete_outline_rounded);
final _voltar =
    find.widgetWithIcon(IconButton, Icons.arrow_back_ios_new_rounded);

void main() {
  // ===================================================================
  // 1. O DIÁLOGO, isolado da tela.
  // ===================================================================
  group('confirmarExclusaoDeMedicao', () {
    /// Monta um botão que abre o diálogo e guarda o que ele devolveu.
    Future<List<bool>> abrirDialogo(WidgetTester tester) async {
      final respostas = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async =>
                      respostas.add(await confirmarExclusaoDeMedicao(context)),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return respostas;
    }

    testWidgets('diz as duas consequências e que não dá para desfazer',
        (tester) async {
      await abrirDialogo(tester);

      // O pedido do autor era explícito nos dois pontos, e o segundo é o que
      // ninguém adivinha olhando a tela: a recomendação cai junto.
      expect(
        find.text(
            'As métricas extraídas desta captura serão apagadas do servidor.'),
        findsOneWidget,
      );
      expect(
        find.text(
            'A recomendação de armação vinculada a ela deixa de existir junto.'),
        findsOneWidget,
      );
      expect(find.text('Não dá para desfazer.'), findsOneWidget);
    });

    testWidgets('fechado POR FORA devolve false', (tester) async {
      final respostas = await abrirDialogo(tester);

      // Toque no barrier, longe do AlertDialog, que é centralizado.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // `showDialog` devolve `null` aqui. O teste existe porque `null` vindo
      // de uma ação IRREVERSÍVEL não pode virar "sim" por descuido — um
      // `?? true`, ou um `!= false`, passaria no caminho feliz e apagaria a
      // medição de quem só quis fechar o diálogo.
      expect(respostas, [false]);
    });

    testWidgets('Cancelar devolve false, Apagar devolve true', (tester) async {
      final respostas = await abrirDialogo(tester);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(respostas, [false]);

      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      // 'Apagar' exato: não casa com o título 'Apagar esta medição?'.
      await tester.tap(find.text('Apagar'));
      await tester.pumpAndSettle();
      expect(respostas, [false, true]);
    });
  });

  // ===================================================================
  // 2. A TELA.
  // ===================================================================
  group('MeasurementDetailScreen: a lixeira no header', () {
    /// Empurra o detalhe sobre uma rota de base e guarda o resultado do pop —
    /// é assim que a `HomeScreen` o abre, e é o resultado que diz à home para
    /// recarregar.
    Future<List<Object?>> abrirDetalhe(
      WidgetTester tester,
      MeasurementRepository repo,
    ) async {
      final resultados = <Object?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async => resultados.add(
                    await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => MeasurementDetailScreen(
                          clientCaptureId: 'uuid-um',
                          repository: repo,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('abrir detalhe'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir detalhe'));
      await tester.pumpAndSettle();
      expect(find.byType(MeasurementDetailScreen), findsOneWidget);
      return resultados;
    }

    /// Confirma no diálogo. Sem `pumpAndSettle`: com o DELETE em voo há um
    /// `CircularProgressIndicator` na tela, que anima para sempre e faria o
    /// `pumpAndSettle` estourar por timeout.
    Future<void> confirmar(WidgetTester tester) async {
      await tester.tap(_lixeira);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apagar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('medição NÃO carregada: lixeira existe, mas desabilitada',
        (tester) async {
      await abrirDetalhe(
        tester,
        _Repo(falhaNoDetalhe: const ApiException(ApiFailure.server)),
      );

      // Não some da tela: some o TOQUE. O DELETE precisa da PK inteira, que
      // só chega dentro da medição carregada.
      expect(_lixeira, findsOneWidget);
      expect(tester.widget<IconButton>(_lixeira).onPressed, isNull);
    });

    testWidgets('medição carregada: lixeira habilitada', (tester) async {
      await abrirDetalhe(tester, _Repo());

      expect(tester.widget<IconButton>(_lixeira).onPressed, isNotNull);
    });

    testWidgets('durante o DELETE o toque NÃO passa duas vezes',
        (tester) async {
      final repo = _Repo()..deleteEmVoo = Completer<void>();
      await abrirDetalhe(tester, repo);

      // Onde a lixeira está ANTES de sumir — é ali que um segundo toque
      // cairia na vida real.
      final ondeEstavaALixeira = tester.getCenter(_lixeira);

      await confirmar(tester);

      expect(repo.chamadasDeDelete, 1);
      // O botão é SUBSTITUÍDO pelo progresso: não existe mais alvo para o
      // segundo toque. Esta é a única trava de reentrância do fluxo — o
      // ViewModel não tem nenhuma, de propósito (404 = sucesso).
      expect(_lixeira, findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // E o voltar também sai do ar, para a tela não ser desmontada com a
      // requisição em voo.
      expect(tester.widget<IconButton>(_voltar).onPressed, isNull);

      // O segundo toque, de verdade, no mesmo ponto.
      await tester.tapAt(ondeEstavaALixeira);
      await tester.pump();
      expect(repo.chamadasDeDelete, 1, reason: 'o segundo toque não passou');

      repo.deleteEmVoo!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('sucesso: sai da tela e devolve true para a home',
        (tester) async {
      final repo = _Repo()..deleteEmVoo = Completer<void>();
      final resultados = await abrirDetalhe(tester, repo);

      await confirmar(tester);
      expect(resultados, isEmpty, reason: 'ainda em voo, não saiu');

      repo.deleteEmVoo!.complete();
      await tester.pumpAndSettle();

      expect(find.byType(MeasurementDetailScreen), findsNothing);
      // `true`, não `null`: é este valor que faz a home recarregar. Com `pop()`
      // sem valor, o card da medição apagada continuaria na lista.
      expect(resultados, [true]);
    });

    testWidgets('falha: NÃO sai da tela e mostra a mensagem do ViewModel',
        (tester) async {
      final repo = _RepoQueFalha();
      final resultados = await abrirDetalhe(tester, repo);

      await confirmar(tester);
      await tester.pumpAndSettle();

      expect(find.byType(MeasurementDetailScreen), findsOneWidget,
          reason: 'falhou: a medição continua lá e a tela também');
      expect(resultados, isEmpty);
      // A mensagem é a que o ViewModel montou, não um texto inventado aqui.
      expect(find.text('Sem conexão com o servidor. Verifique sua internet.'),
          findsOneWidget);
      // E dá para tentar de novo.
      expect(tester.widget<IconButton>(_lixeira).onPressed, isNotNull);
    });
  });
}
