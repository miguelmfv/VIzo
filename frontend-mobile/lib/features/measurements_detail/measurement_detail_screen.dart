// lib/features/measurements_detail/measurement_detail_screen.dart

import 'package:flutter/material.dart';

import '../../data/models/measurement_detail.dart';
import '../../data/repository/measurement_repository.dart';
import '../../shared/constants/formato_rotulos.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/app_navigation_bar.dart';
import 'measurement_detail_view_model.dart';
import 'widgets/face_landmarks_sketch.dart';
import 'widgets/recommendation_sheet.dart';

class MeasurementDetailScreen extends StatefulWidget {
  /// `client_capture_id` da medição — o mesmo UUID que o app gerou na
  /// captura e que o backend usa como chave de busca.
  final String clientCaptureId;
  final MeasurementRepository repository;

  const MeasurementDetailScreen({
    super.key,
    required this.clientCaptureId,
    required this.repository,
  });

  @override
  State<MeasurementDetailScreen> createState() =>
      _MeasurementDetailScreenState();
}

class _MeasurementDetailScreenState extends State<MeasurementDetailScreen> {
  late final MeasurementDetailViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = MeasurementDetailViewModel(
      repository: widget.repository,
      clientCaptureId: widget.clientCaptureId,
    )..load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _backToRoot() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _Header(onBack: () => Navigator.of(context).maybePop()),
            Expanded(
              child: ListenableBuilder(
                listenable: _viewModel,
                builder: (context, _) => _Body(viewModel: _viewModel),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: AppNavigationBar(
        currentIndex: 0,
        onTap: (_) => _backToRoot(),
        // A câmera é aberta pela MainScaffold, que é quem recarrega o
        // histórico depois do envio. Daqui, voltamos para ela.
        onCapture: _backToRoot,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onBack;

  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: AppColors.textPrimary, size: 20),
            onPressed: onBack,
          ),
          const SizedBox(width: 4),
          Text('Vizo', style: Theme.of(context).appBarTheme.titleTextStyle),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  final MeasurementDetailViewModel viewModel;

  const _Body({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    switch (viewModel.status) {
      case MeasurementDetailStatus.idle:
      case MeasurementDetailStatus.loading:
        return const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        );
      case MeasurementDetailStatus.error:
        return _ErrorState(
          message: viewModel.errorMessage ?? 'Erro desconhecido.',
          onRetry: viewModel.load,
        );
      case MeasurementDetailStatus.loaded:
        return _LoadedContent(viewModel: viewModel);
    }
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded,
              color: AppColors.error, size: 40),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: onRetry, child: const Text('Tentar novamente')),
        ],
      ),
    );
  }
}

class _LoadedContent extends StatelessWidget {
  final MeasurementDetailViewModel viewModel;

  const _LoadedContent({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final measurement = viewModel.measurement!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PhotoCard(measurement: measurement),
          const SizedBox(height: 16),
          _ResultCard(viewModel: viewModel),
        ],
      ),
    );
  }
}

/// Formata para "dd/MM/yyyy HH:mm" sem depender do pacote intl.
String _formatCapturedAt(DateTime dateTime) {
  String twoDigits(int n) => n.toString().padLeft(2, '0');

  final local = dateTime.toLocal();
  final day = twoDigits(local.day);
  final month = twoDigits(local.month);
  final year = local.year.toString();
  final hour = twoDigits(local.hour);
  final minute = twoDigits(local.minute);

  return '$day/$month/$year $hour:$minute';
}

class _PhotoCard extends StatelessWidget {
  final Measurement measurement;

  const _PhotoCard({required this.measurement});

  @override
  Widget build(BuildContext context) {
    final formattedTime = _formatCapturedAt(measurement.capturedAt);
    final pointCount = FaceLandmarksSketch.countPoints(
      measurement.contours,
      measurement.landmarks,
    );
    final contourCount = measurement.contours.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // O payload da medição não traz o nome do titular (o
          // MeasurementSerializer não tem campo de usuário), então o título
          // é a própria captura. O nome aparece na listagem, que usa o
          // MeasurementListSerializer e tem `user_name`.
          Text('Detalhes da Captura', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(formattedTime, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(12),
            // Nenhuma imagem é guardada nem enviada (é o princípio central
            // do projeto), então o que a tela mostra são os pontos da
            // própria medição, plotados num plano 2D.
            child: FaceLandmarksSketch(
              contours: measurement.contours,
              landmarks: measurement.landmarks,
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              '$pointCount pontos · $contourCount contornos',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final MeasurementDetailViewModel viewModel;

  /// Placeholder dos dois campos quando NÃO há recomendação utilizável.
  ///
  /// Continua existindo, e continua sendo o estado mais comum: medição feita
  /// antes do recomendador, recomendação que falhou na busca, ou
  /// `Recommendation` gravada com `face_shape` e `frame_ranking` vazios. São
  /// os quatro caminhos de D-75, e em todos eles estes dois campos ficam
  /// assim e o botão do popup não aparece.
  static const String _semRecomendacao = 'ainda não calculado';

  const _ResultCard({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    // `null` aqui significa "sem recomendação utilizável", e cobre os quatro
    // caminhos de D-75 — o ViewModel já os colapsou todos em `null`.
    final recomendacao = viewModel.recommendation;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ResultLine(
            label: 'Formato do rosto:',
            // Vocabulário de ROSTO.
            value: recomendacao == null
                ? _semRecomendacao
                : rotuloDeRostoVisivel(recomendacao.faceShape),
          ),
          const SizedBox(height: 10),
          _ResultLine(
            label: 'Principal formato da armação recomendada:',
            // Vocabulário de ARMAÇÃO, e é o PRIMEIRO do ranking — não o
            // `recommended_format` do payload, que é redundante com ele. O
            // ranking é a fonte da ordem, e `frameRanking` já está ordenado
            // por `posicao`. `.first` é seguro aqui porque uma recomendação
            // não-nula tem ranking não vazio por `temRecomendacaoUtilizavel`.
            value: recomendacao == null
                ? _semRecomendacao
                : rotuloDeArmacaoVisivel(recomendacao.frameRanking.first.formato),
          ),

          // O BOTÃO NOVO (D-71). Só aparece quando há recomendação utilizável
          // (D-75). Não substitui o 'mostrar mais' logo abaixo: aquele expande
          // as métricas da medição aqui mesmo, este abre o popup com o texto
          // da recomendação. São duas coisas diferentes.
          if (recomendacao != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.icon(
                onPressed: () =>
                    mostrarRecommendationSheet(context, recomendacao),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text(kRecomendacaoBotaoAbrir),
              ),
            ),
          ],

          const SizedBox(height: 14),
          GestureDetector(
            onTap: viewModel.toggleExpanded,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                AnimatedRotation(
                  turns: viewModel.isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down_rounded,
                      color: AppColors.accent),
                ),
                const SizedBox(width: 4),
                Text(
                  viewModel.isExpanded ? 'mostrar menos' : 'mostrar mais',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontFamily: 'DMSans',
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: viewModel.isExpanded
                ? _MetricsSection(metrics: viewModel.extraMetrics)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ResultLine extends StatelessWidget {
  final String label;
  final String value;

  const _ResultLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontFamily: 'DMSans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Seção "mostrar mais": as métricas da própria medição.
///
/// Substitui a antiga `_FullDetailsSection`, que lia
/// `viewModel.isLoadingFullDetails`, `fullDetailsError` e `fullDetails` —
/// uma API que o ViewModel não tem mais (ele foi reescrito para trazer tudo
/// numa chamada só) e que por isso nem compilava. Não havia como salvar
/// aquela seção: ela mostrava "probabilidades por formato", que dependem do
/// serviço de recomendação, que não existe.
class _MetricsSection extends StatelessWidget {
  final Map<String, dynamic> metrics;

  const _MetricsSection({required this.metrics});

  @override
  Widget build(BuildContext context) {
    if (metrics.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 6),
          Text('Métricas extraídas',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...metrics.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      e.key,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _formatValue(e.value),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontFamily: 'DMSans',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// As razões já vêm com 4 casas do app; pose e expressão vêm com precisão
  /// plena e ficariam ilegíveis na tela.
  static String _formatValue(dynamic value) {
    if (value is double) return value.toStringAsFixed(4);
    return '$value';
  }
}
