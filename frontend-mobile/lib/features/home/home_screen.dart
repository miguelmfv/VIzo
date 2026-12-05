import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/measurement_summary.dart';
import '../../shared/constants/date_format.dart';
import '../../shared/themes/app_theme.dart';
import '../measurements_detail/measurement_detail_screen.dart';
import 'home_view_model.dart';
import 'widgets/measurement_card.dart';

/// Histórico de medições do titular autenticado.
///
/// Recebe o `HomeViewModel` de fora (da `MainScaffold`) em vez de criar o
/// seu: é a `MainScaffold` que abre a câmera, portanto é ela que sabe quando
/// o histórico precisa ser recarregado. Como o VM não é desta tela, ela
/// também NÃO o descarta.
class HomeScreen extends StatelessWidget {
  final HomeViewModel viewModel;

  const HomeScreen({super.key, required this.viewModel});

  /// Abre o detalhe e ESPERA o resultado: a tela de detalhe devolve `true`
  /// por `pop` quando a medicao foi apagada, e so com o `await` esse `true`
  /// chega aqui. Sem ele o card continuava na tela depois da exclusao,
  /// apontando para uma medicao que o servidor ja nao tem -- e toca-lo abria
  /// um detalhe que responde 404.
  ///
  /// O `<bool>` tambem e necessario: `push` sem tipo devolve `Future<dynamic>`
  /// e o `pop(true)` do outro lado nao tem como ser lido.
  Future<void> _openDetail(BuildContext context, String clientCaptureId) async {
    final apagou = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MeasurementDetailScreen(
          clientCaptureId: clientCaptureId,
          repository: viewModel.repository,
        ),
      ),
    );

    // `pop` sem valor (botao de voltar) devolve null, nao false: so recarrega
    // quando o detalhe AFIRMA que apagou. Nenhum uso de `context` depois do
    // await -- quem recarrega e o ViewModel, que nao depende da arvore.
    if (apagou == true) await viewModel.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // ── AppBar ───────────────────────────────────────────
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: const LinearGradient(
                  colors: [AppColors.accent, AppColors.purple],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Icon(
                Icons.straighten_rounded,
                size: 16,
                color: Colors.black87,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              // Era 'MediLog', nome de uma versão anterior do app.
              'Vizo',
              style: GoogleFonts.interTight(
                fontSize: 22,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),

      // ── Body ─────────────────────────────────────────────
      // Column (em vez de CustomScrollView): o título fica fixo no topo,
      // só a lista dentro do Expanded rola.
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 28, bottom: 20),
              child: Text(
                'Últimas capturas',
                style: GoogleFonts.interTight(
                  fontSize: 24,
                  fontWeight: FontWeight.w200,
                  color: AppColors.textPrimary,
                ),
              ).animate().fadeIn(duration: 400.ms).slideY(
                    begin: -0.1,
                    end: 0,
                    duration: 400.ms,
                    curve: Curves.easeOut,
                  ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: viewModel,
                builder: (context, _) => _HomeBody(
                  viewModel: viewModel,
                  onTapMeasurement: (id) => _openDetail(context, id),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  final HomeViewModel viewModel;
  final ValueChanged<String> onTapMeasurement;

  const _HomeBody({required this.viewModel, required this.onTapMeasurement});

  @override
  Widget build(BuildContext context) {
    switch (viewModel.status) {
      case HomeStatus.idle:
      case HomeStatus.loading:
        return const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        );

      case HomeStatus.error:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: AppColors.error, size: 40),
              const SizedBox(height: 12),
              Text(
                viewModel.errorMessage ?? 'Erro desconhecido.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: viewModel.load,
                child: const Text('Tentar novamente'),
              ),
            ],
          ),
        );

      case HomeStatus.loaded:
        if (viewModel.measurements.isEmpty) {
          return RefreshIndicator(
            onRefresh: viewModel.load,
            child: ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 80),
                  child: Text(
                    'Nenhuma medição ainda.\n'
                    'Tire sua primeira foto para começar.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: viewModel.load,
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: viewModel.measurements.length,
            itemBuilder: (context, index) {
              final MeasurementSummary m = viewModel.measurements[index];
              final int total = viewModel.measurements.length;
              return MeasurementCard(
                // A lista vem do backend da MAIS RECENTE para a mais antiga,
                // entao o numero de captura e o complemento do indice: o
                // ultimo card e a Captura 1. Nao existe campo de ordem no
                // contrato, e inventar um seria tarefa de backend.
                //
                // LIMITE CONHECIDO: `total` e o tamanho da PAGINA carregada, e
                // o app le so a primeira (LimitOffsetPagination, PAGE_SIZE
                // 100). Acima de 100 capturas a numeracao fica deslocada. O
                // conserto limpo e o `count` do envelope do DRF, que a
                // listagem ja devolve e o app descarta hoje.
                captureNumber: total - index,
                recencia: index == 0
                    ? CapturaRecente.ultima
                    : index == 1
                        ? CapturaRecente.penultima
                        : null,
                faceFormat: m.faceShape,
                frameFormat: m.topFrameFormat,
                date: formatRelativeDate(m.capturedAt),
                index: index,
                onTap: () => onTapMeasurement(m.clientCaptureId),
              );
            },
          ),
        );
    }
  }
}
