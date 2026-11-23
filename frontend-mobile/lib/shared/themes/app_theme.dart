// lib/core/theme/app_theme.dart
//
// Centraliza TODA a identidade visual do app.
// Para mudar cores/fontes, edite apenas este arquivo.

import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── Superfícies ──────────────────────────────────────────
  static const background  = Color(0xFF0D0F14);
  static const surface     = Color(0xFF161920);
  static const card        = Color(0xFF1E2230);
  static const border      = Color(0xFF2A2F42);

  // ── Marca ────────────────────────────────────────────────
  static const accent      = Color(0xFF4FFFB0); // verde-menta
  static const accentDark  = Color(0xFF2EE89A);
  static const purple      = Color(0xFF7C6DFA);

  // ── Texto ────────────────────────────────────────────────
  static const textPrimary = Color(0xFFE8ECF4);

  /// Texto de apoio legivel: 6,31:1 sobre `card` e 7,64:1 sobre `background`,
  /// os dois acima do 4,5:1 de WCAG AA. E o proprio `textMuted` clareado um
  /// degrau, mesma familia de matiz.
  ///
  /// `textMuted` continua existindo e NAO foi alterado (19 usos em 9
  /// arquivos); ele reprova no AA onde e texto, e trocar os outros usos e
  /// tarefa propria.
  static const textSecondary = Color(0xFF9AA3C0);

  static const textMuted   = Color(0xFF6B7390);

  // ── Semântica ────────────────────────────────────────────
  static const success     = Color(0xFF4FFFB0);
  static const warning     = Color(0xFFFFB830);
  static const error       = Color(0xFFFF5C72);
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.background,

    colorScheme: const ColorScheme.dark(
      surface:   AppColors.surface,
      primary:   AppColors.accent,
      secondary: AppColors.purple,
      error:     AppColors.error,
      onSurface: AppColors.textPrimary,
    ),

    // ── Tipografia ─────────────────────────────────────────
    fontFamily: 'DMSans',
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        fontFamily: 'DMSerifDisplay',
        fontSize: 32,
        color: AppColors.textPrimary,
        letterSpacing: -0.5,
      ),
      displayMedium: TextStyle(
        fontFamily: 'DMSerifDisplay',
        fontSize: 24,
        color: AppColors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: 'DMSans',
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: 'DMSans',
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'DMSans',
        fontSize: 13,
        color: AppColors.textMuted,
        height: 1.5,
      ),
      labelSmall: TextStyle(
        fontFamily: 'DMSans',
        fontSize: 10,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.08,
        color: AppColors.textMuted,
      ),
    ),

    // ── AppBar ─────────────────────────────────────────────
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'DMSerifDisplay',
        fontSize: 22,
        color: AppColors.accent,
        letterSpacing: -0.3,
      ),
    ),

    // ── BottomNavigationBar ────────────────────────────────
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      indicatorColor: AppColors.accent.withValues(alpha: 0.15),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
          fontFamily: 'DMSans',
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: AppColors.textMuted,
        ),
      ),
    ),

    // ── Card ───────────────────────────────────────────────
/*    cardTheme: CardTheme(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      margin: EdgeInsets.zero,
    ),*/

    // ── Divider ────────────────────────────────────────────
    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 0,
    ),
  );
}