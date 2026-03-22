import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../camera_view_model.dart';
import 'face_guide_overlay.dart';

class CameraPreviewArea extends StatelessWidget {
  final CameraViewModel viewModel;

  const CameraPreviewArea({required this.viewModel});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Preview da câmera real (quando disponível)
              if (viewModel.isCameraReady && viewModel.cameraController != null)
                CameraPreview(viewModel.cameraController!)
              else
              // Estado de loading / câmera não inicializada
                const Center(
                  child: CircularProgressIndicator(
                    color: Colors.white38,
                    strokeWidth: 1.5,
                  ),
                ),

              // Overlay: guia oval de rosto + corner brackets
              const FaceGuideOverlay(),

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