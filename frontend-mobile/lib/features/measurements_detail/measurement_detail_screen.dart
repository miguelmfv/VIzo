// lib/features/measurement_detail/measurement_detail_screen.dart

import 'package:flutter/material.dart';
import '../../data/models/measurement_detail.dart';
import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/app_navigation_bar.dart';
import '../../data/repository/measurement_repository.dart';
import 'measurement_detail_view_model.dart';
import 'widgets/face_landmarks_sketch.dart';

class MeasurementDetailScreen extends StatefulWidget {
  final String measurementId;
  final MeasurementRepository repository;

  const MeasurementDetailScreen({
    super.key,
    required this.measurementId,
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
      measurementId: widget.measurementId,
    )..load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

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
        onTap: (_) => Navigator.of(context).popUntil((r) => r.isFirst),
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
          FilledButton(onPressed: onRetry, child: const Text('Tentar novamente')),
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

  final day = twoDigits(dateTime.day);
  final month = twoDigits(dateTime.month);
  final year = dateTime.year.toString();
  final hour = twoDigits(dateTime.hour);
  final minute = twoDigits(dateTime.minute);

  return '$day/$month/$year $hour:$minute';
}

class _PhotoCard extends StatelessWidget {
  final MeasurementDetail measurement;

  const _PhotoCard({required this.measurement});

  @override
  Widget build(BuildContext context) {
    final formattedTime = _formatCapturedAt(measurement.capturedAt);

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
          Text(measurement.username,
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(formattedTime, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.all(12)//,
            //child: FaceLandmarksSketch(landmarks: measurement.landmarks),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  final MeasurementDetailViewModel viewModel;

  const _ResultCard({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final measurement = viewModel.measurement!;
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
          _ResultLine(label: 'Formato do rosto:', value: measurement.username),
          const SizedBox(height: 10),
          _ResultLine(
            label: 'Formato da armação recomendada:',
            value: measurement.username,
          ),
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
                ? _FullDetailsSection(viewModel: viewModel)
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

class _FullDetailsSection extends StatelessWidget {
  final MeasurementDetailViewModel viewModel;

  const _FullDetailsSection({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    if (viewModel.isLoadingFullDetails) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              color: AppColors.accent,
              strokeWidth: 2.4,
            ),
          ),
        ),
      );
    }

    if (viewModel.fullDetailsError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          viewModel.fullDetailsError!,
          style: const TextStyle(color: AppColors.error, fontSize: 12),
        ),
      );
    }

    final details = viewModel.fullDetails;
    if (details == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 6),
          Text('Probabilidades por formato',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...details.shapeProbabilities.entries.map(
                (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key, style: Theme.of(context).textTheme.bodyMedium),
                  Text('${(e.value * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontFamily: 'DMSans',
                        fontWeight: FontWeight.w500,
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('Métricas extraídas',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...details.rawMetrics.entries.map(
                (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key, style: Theme.of(context).textTheme.bodyMedium),
                  Text('${e.value}',
                      style: const TextStyle(color: AppColors.textPrimary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}