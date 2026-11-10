import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../shared/themes/app_theme.dart';

class MeasurementCard extends StatelessWidget {
  /// Nome do titular, como o backend o devolve na listagem (`user_name`).
  final String name;

  /// Formato do rosto e da armação recomendada.
  ///
  /// Nulos enquanto o backend não gerar recomendação — e o campo continua
  /// na tela, com placeholder, em vez de ser removido. Quando o serviço de
  /// decisão existir, é só passar o valor.
  final String? faceFormat;
  final String? frameFormat;

  final String date;
  final int index; // usado para escalonar a animação de entrada
  final VoidCallback? onTap;

  static const String _placeholder = 'a definir';

  const MeasurementCard({
    super.key,
    required this.name,
    required this.date,
    required this.index,
    this.faceFormat,
    this.frameFormat,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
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
            Text(
              name,
              style: GoogleFonts.dmSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'rosto ${faceFormat ?? _placeholder} · '
              'armação ${frameFormat ?? _placeholder}',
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
      ),
    )
        .animate(delay: Duration(milliseconds: 60 * index))
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.12, end: 0, duration: 300.ms, curve: Curves.easeOut);
  }
}