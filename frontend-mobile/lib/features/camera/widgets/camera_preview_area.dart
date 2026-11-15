import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../camera_view_model.dart';
import 'face_guide_overlay.dart';

class CameraPreviewArea extends StatelessWidget {
  final CameraViewModel viewModel;

  /// false = Opção A: mostra a imagem inteira, com faixas nas laterais (letterbox).
  /// true  = Opção B: preenche o card inteiro, cortando as bordas (cover).
  final bool fillArea;

  const CameraPreviewArea({
    super.key,
    required this.viewModel,
    this.fillArea = false,
  });

  /// Monta o preview sem esticar a imagem.
  ///
  /// O Stack abaixo usa StackFit.expand, que força o tamanho exato do card em
  /// todos os filhos. Se o CameraPreview receber esse tamanho "apertado", ele
  /// ignora a proporção da câmera e estica. Por isso ele nunca pode ficar
  /// direto no Stack: precisa de um Center (A) ou de um FittedBox (B).
  Widget _buildPreview(CameraController controller) {
    final previewSize = controller.value.previewSize;

    // [T4-INSTRUMENTACAO] temporário: geometria real do preview.
    if (kDebugMode) {
      debugPrint('[T4-preview] previewSize=$previewSize'
          ' aspectRatio=${controller.value.aspectRatio}'
          ' fillArea=$fillArea');
    }

    // Opção A (ou tamanho ainda desconhecido): constraints soltas pelo Center.
    if (!fillArea || previewSize == null) {
      return Center(child: CameraPreview(controller));
    }

    // Opção B: previewSize vem em paisagem (largura > altura). Como a tela é
    // travada em retrato, invertemos largura e altura. O FittedBox escala esse
    // tamanho para cobrir o card mantendo a proporção; o que passar do card é
    // cortado pelo ClipRRect de fora.
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: previewSize.height,
        height: previewSize.width,
        child: CameraPreview(controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = viewModel.cameraController;
    final showPreview = viewModel.isCameraReady &&
        controller != null &&
        controller.value.isInitialized;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Preview da câmera real (quando disponível)
              if (showPreview)
                _buildPreview(controller)
              else
              // Estado de loading / câmera não inicializada
                const Center(
                  child: CircularProgressIndicator(
                    color: Colors.white38,
                    strokeWidth: 1.5,
                  ),
                ),

              // Overlay: guia oval de rosto + corner brackets
              const FaceGuideOverlay(logGeometry: true),

              // Label de instrução (bottom da câmera)
              const Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    'POSICIONE SEU ROSTO',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 2.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}