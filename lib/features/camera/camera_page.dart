import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'camera_view_model.dart';
import 'widgets/face_guide_overlay.dart';
import 'widgets/camera_controls.dart';

/// CameraPage — Tela de câmera para captura facial
///
/// Arquitetura: Clean Architecture + MVVM
/// Camada: Presentation → Page
///
/// Não possui BottomNavigationBar (removida via SystemChrome).
class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage>
    with WidgetsBindingObserver {

      late final CameraViewModel _viewModel;

      @override
      void initState() {
        super.initState();
        WidgetsBinding.instance.addObserver(this);

        // Trava orientação em portrait
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
        ]);

        // Remove barra de status/navegação inferior (imersão total)
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

        _viewModel = CameraViewModel();
        _viewModel.initCamera();
      }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _viewModel.dispose();

    // Restaura UI ao sair
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pausa/retoma câmera conforme ciclo de vida do app
    if (state == AppLifecycleState.inactive) {
      _viewModel.disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _viewModel.initCamera();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // Sem AppBar padrão — header customizado
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (context, _) {
            return Column(
              children: [
                // ── 1. HEADER ──────────────────────────────────────
                _CameraHeader(
                  onBack: () => Navigator.of(context).pop(),
                ),

                // ── 2. CÂMERA ──────────────────────────────────────
                Expanded(
                  child: _CameraPreviewArea(viewModel: _viewModel),
                ),

                // ── 3. CONTROLES ───────────────────────────────────
                CameraControlsBar(
                  isCapturing: _viewModel.isCapturing,
                  isFlashOn: _viewModel.isFlashOn,
                  onCapture: _handleCapture,
                  onFlipCamera: _viewModel.flipCamera,
                  onToggleFlash: _viewModel.toggleFlash,
                ),

                const SizedBox(height: 16),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleCapture() async {
    // Feedback háptico ao capturar
    HapticFeedback.mediumImpact();

    final imagePath = await _viewModel.capturePhoto();

    if (!mounted) return;

    if (imagePath != null) {
      // TODO: navegar para tela de confirmação/preview
      // Navigator.of(context).push(
      //   MaterialPageRoute(builder: (_) => PhotoPreviewPage(path: imagePath)),
      // );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto capturada com sucesso!')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Erro ao capturar foto.')),
      );
    }
  }
}

// ─────────────────────────────────────────────
// WIDGET: Header
// ─────────────────────────────────────────────
class _CameraHeader extends StatelessWidget {
  final VoidCallback onBack;

  const _CameraHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Logo/nome centralizado
          const Text(
            'FaceID',                   // 🔁 Substituir pelo nome real do app
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),

          // Botão voltar — alinhado à esquerda
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: 'Voltar',
              button: true,
              child: GestureDetector(
                onTap: onBack,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.15),
                    ),
                  ),
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// WIDGET: Área da câmera
// ─────────────────────────────────────────────
class _CameraPreviewArea extends StatelessWidget {
  final CameraViewModel viewModel;

  const _CameraPreviewArea({required this.viewModel});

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