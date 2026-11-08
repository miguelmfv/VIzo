import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/measurement_detail.dart';
import '../../shared/constants/date_format.dart';
import '../../shared/themes/app_theme.dart';
import '../../data/repository/measurement_repository.dart';
import '../measurements_detail/measurement_detail_screen.dart';
import 'home_view_model.dart';
import 'widgets/measurement_card.dart';

class HomeScreen extends StatefulWidget {
  final MeasurementRepository repository;

  const HomeScreen({super.key, required this.repository});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = HomeViewModel(repository: widget.repository)..load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  void _openDetail(String measurementId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MeasurementDetailScreen(
          measurementId: measurementId,
          repository: widget.repository,
        ),
      ),
    );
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
              'MediLog',
              style: GoogleFonts.dmSerifDisplay(
                fontSize: 22,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppColors.card,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(
                Icons.person_outline_rounded,
                size: 18,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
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
                'últimas fotos batidas',
                style: GoogleFonts.dmSerifDisplay(
                  fontSize: 24,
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
                listenable: _viewModel,
                builder: (context, _) => _HomeBody(
                  viewModel: _viewModel,
                  onTapMeasurement: _openDetail,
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
          return Center(
            child: Text(
              'Nenhuma medição ainda.\nTire sua primeira foto para começar.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: viewModel.load,
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: viewModel.measurements.length,
            itemBuilder: (context, index) {
              final MeasurementDetail m = viewModel.measurements[index];
              return MeasurementCard(
                name: m.,
                //faceFormat: m.faceShape,
                //frameFormat: m.recommendedFrameShape,
                date: formatRelativeDate(m.capturedAt),
                index: index,
                onTap: () => onTapMeasurement(m.uuid),
              );
            },
          ),
        );
    }
  }
}