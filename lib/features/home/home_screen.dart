import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:medilog/shared/widgets/app_navigation_bar.dart';
import '../../shared/themes/app_theme.dart';
import 'widgets/measurement_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  // ── Dados estáticos (placeholder visual) ──────────────────
  // Estes valores são apenas para preencher o layout.
  // Futuramente virão do ViewModel + Repositório.
  static const _cards = [
    (
    name: 'nome_01',
    faceFormat: 'FORMATO_X',
    frameFormat: 'FORMATO_Y',
    date: 'hoje · 14:32',
    ),
    (
    name: 'nome_02',
    faceFormat: 'FORMATO_X',
    frameFormat: 'FORMATO_Y',
    date: 'ontem · 09:15',
    ),
    (
    name: 'nome_03',
    faceFormat: 'FORMATO_X',
    frameFormat: 'FORMATO_Y',
    date: '16/02 · 11:00',
    ),
    (
    name: 'nome_04',
    faceFormat: 'FORMATO_X',
    frameFormat: 'FORMATO_Y',
    date: '15/02 · 08:45',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // ── AppBar ───────────────────────────────────────────
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Row(
          children: [
            // Ícone / logo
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
        // Avatar do usuário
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
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: CustomScrollView(
          slivers: [
            // Título "últimas fotos batidas"
            SliverToBoxAdapter(
              child: Padding(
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
            ),

            // Cards estáticos
            SliverList.builder(
              itemCount: _cards.length,
              itemBuilder: (context, index) {
                final c = _cards[index];
                return MeasurementCard(
                  name: c.name,
                  faceFormat: c.faceFormat,
                  frameFormat: c.frameFormat,
                  date: c.date,
                  index: index,
                );
              },
            ),

            // Espaço para o nav bar não cobrir o último card
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      ),

      // ── Bottom Navigation Bar ─────────────────────────────
      bottomNavigationBar: const AppNavigationBar(),
    );
  }
}