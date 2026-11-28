import 'package:flutter/material.dart';
import '../themes/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

class AppNavigationBar extends StatelessWidget {
  final int currentIndex;
  final void Function(int) onTap;

  /// Quem navega para a câmera é o `MainScaffold`, não esta barra: ele é
  /// que precisa saber da volta para recarregar o histórico. Antes o push
  /// acontecia aqui dentro, e o resultado da captura se perdia.
  final VoidCallback onCapture;

  const AppNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onCapture,
  });

  @override
  Widget build(BuildContext context) {
    return Container(height: 72,
      decoration: const BoxDecoration(
        color: AppColors.surface,
          border: Border(
                top: BorderSide(color: AppColors.border)
          )
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            NavItem(
              icon: Icons.home_rounded,
              label: 'Início',
              isActive: currentIndex == 0,
              ontap: () => onTap(0),
            ),

            GestureDetector(
              onTap: onCapture,
              child: Container(
                width: 54,
                height: 54,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    colors: [AppColors.accent, AppColors.accent, AppColors.purple, AppColors.purple],
                    begin: Alignment.bottomLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.02, 0.98, 1],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.textPrimary.withValues(alpha: 0.09),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.black87,
                  size: 26,
                ),
              ),
            ),

            NavItem(
                icon: Icons.person_outline_rounded,
                label: 'Perfil',
                isActive: currentIndex == 1,
                ontap: () => onTap(1),
            ),
        ],
      ),
    );
  }

}
class NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback ontap;

  const NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.ontap
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? AppColors.accent : AppColors.textMuted;
    return GestureDetector(
      onTap: ontap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 4),
            Text(
              label,
              style: GoogleFonts.dmSans(
                fontSize: 14,
                color: color,
                fontWeight:
                isActive ? FontWeight.w600 : FontWeight.w400,
              ),
            )
          ],
        ),
      ),
    );
  }
}