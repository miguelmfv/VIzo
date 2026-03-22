import 'package:face_app/features/camera/widgets/camera_header.dart';
import 'package:face_app/features/camera/widgets/camera_preview_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'camera_view_model.dart';
import 'widgets/camera_controls.dart';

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
                CameraHeader(
                  onBack: () => Navigator.of(context).pop(),
                ),

                Expanded(
                  child: CameraPreviewArea(viewModel: _viewModel),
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