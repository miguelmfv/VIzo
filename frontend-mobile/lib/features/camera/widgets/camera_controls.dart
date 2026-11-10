import 'package:flutter/material.dart';

/// CameraControlsBar — Barra inferior de controles da câmera
///
/// Contém:
///  - Botão flip câmera (esquerda)
///  - Botão capturar foto (centro, maior)
///  - Botão toggle flash (direita)
///
/// Sem BottomNavigationBar — esta tela é imersiva.
class CameraControlsBar extends StatelessWidget {
  final bool isCapturing;
  final bool isFlashOn;
  final VoidCallback onCapture;
  final VoidCallback onFlipCamera;
  final VoidCallback onToggleFlash;

  const CameraControlsBar({
    super.key,
    required this.isCapturing,
    required this.isFlashOn,
    required this.onCapture,
    required this.onFlipCamera,
    required this.onToggleFlash,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Flip câmera ──────────────────────
          Semantics(
            label: 'Trocar câmera',
            button: true,
            child: _IconControlButton(
              icon: Icons.flip_camera_ios_rounded,
              onTap: onFlipCamera,
            ),
          ),

          // ── Capturar foto ─────────────────────
          Semantics(
            label: 'Tirar foto',
            button: true,
            child: _CaptureButton(
              isLoading: isCapturing,
              onTap: isCapturing ? null : onCapture,
            ),
          ),

          // ── Flash ─────────────────────────────
          Semantics(
            label: isFlashOn ? 'Desativar flash' : 'Ativar flash',
            button: true,
            child: _IconControlButton(
              icon: isFlashOn
                  ? Icons.flash_on_rounded
                  : Icons.flash_off_rounded,
              onTap: onToggleFlash,
              isActive: isFlashOn,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Botão circular de ícone ─────────────────────────────
class _IconControlButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool isActive;

  const _IconControlButton({
    required this.icon,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isActive
              ? Colors.white.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.08),
          border: Border.all(
            color: isActive
                ? Colors.white.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.15),
          ),
        ),
        child: Icon(
          icon,
          color: Colors.white,
          size: 22,
        ),
      ),
    );
  }
}

// ─── Botão de captura ────────────────────────────────────
class _CaptureButton extends StatelessWidget {
  final bool isLoading;
  final VoidCallback? onTap;

  const _CaptureButton({
    required this.isLoading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white,
            width: 3,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isLoading
                  ? Colors.white54
                  : Colors.white,
            ),
            child: isLoading
                ? const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.black54,
                  strokeWidth: 2,
                ),
              ),
            )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}