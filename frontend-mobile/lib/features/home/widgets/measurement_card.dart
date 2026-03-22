// lib/features/home/presentation/widgets/measurement_card.dart
//
// Card estático do histórico.
// Recebe strings simples — sem model, sem Hive, sem provider.

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../shared/themes/app_theme.dart';

class MeasurementCard extends StatelessWidget {
  final String name;
  final String faceFormat;
  final String frameFormat;
  final String date;
  final int index; // usado para escalonar a animação de entrada

  const MeasurementCard({
    super.key,
    required this.name,
    required this.faceFormat,
    required this.frameFormat,
    required this.date,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // nome_01
          Text(
            name,
            style: GoogleFonts.dmSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          // rosto FORMATO_X - armação FORMATO_Y
          Text(
            'rosto $faceFormat – armação $frameFormat',
            style: GoogleFonts.dmSans(
              fontSize: 12,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            date,
            style: GoogleFonts.dmSans(
              fontSize: 10,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    )
        .animate(delay: Duration(milliseconds: 60 * index))
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.12, end: 0, duration: 300.ms, curve: Curves.easeOut);
  }
}