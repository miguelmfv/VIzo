import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../shared/themes/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

class AppNavigationBar extends StatelessWidget {
  const AppNavigationBar();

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
              isActive: true,
              ontap: () {}
            ),

            GestureDetector(
              onTap: () {},
              child: Container(
                width: 54,
                height: 54,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    colors: [AppColors.accentDark, AppColors.warning, AppColors.surface],
                    begin: AlignmentGeometry.bottomLeft,
                    end: AlignmentGeometry.centerRight
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withOpacity(0.3),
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
                isActive: false,
                ontap: () {}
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