import 'dart:io';

import 'package:face_app/features/camera/widgets/camera_header.dart';
import 'package:face_app/features/camera/widgets/camera_preview_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/themes/app_theme.dart';
import '../face_analysis/face_analysis_exception.dart';
import 'camera_view_model.dart';
import 'widgets/camera_controls.dart';

/// Tela de captura.
///
/// Fecha devolvendo `true` quando uma captura foi enviada com sucesso — é
/// assim que a `MainScaffold` sabe que precisa recarregar o histórico
/// (decisão D-2: não navegamos para o detalhe, porque o POST não devolve
/// recomendação).
class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  late final CameraViewModel _viewModel;

  /// Avisos do ViewModel (foto capturada, erros de câmera, permissão).
  /// Antes nada consumia este stream e os avisos se perdiam.
  late final Stream<CameraMessage> _messages;

  bool _sentSomething = false;

  @override
  void initState() {
    super.initState();

    // Trava orientação em portrait
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);

    // Remove barra de status/navegação inferior (imersão total)
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _viewModel = CameraViewModel();
    _messages = _viewModel.messages;
    _viewModel.initCamera();
  }

  @override
  void dispose() {
    _viewModel.dispose();

    // Restaura UI ao sair
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  // Esta tela NÃO observa mais o ciclo de vida do app.
  //
  // O `CameraViewModel` já é um `WidgetsBindingObserver` e trata as
  // transições com cuidado: ignora mudanças durante inicialização e captura
  // (o diálogo de permissão deixa o app `inactive` por um instante) e só
  // reabre a câmera se foi ele mesmo que a liberou. A tela tinha um observer
  // paralelo que chamava `disposeCamera()`/`initCamera()` sem nenhuma dessas
  // guardas, então os dois disputavam o controller — abrir e fechar a câmera
  // em sequência no mesmo evento de ciclo de vida.

  void _showMessage(
    String text, {
    bool isError = false,
    SnackBarAction? action,
  }) {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: isError ? AppColors.error : AppColors.card,
        behavior: SnackBarBehavior.floating,
        duration: action == null
            ? const Duration(seconds: 3)
            : const Duration(seconds: 8),
        action: action,
      ),
    );
  }

  void _close() => Navigator.of(context).pop(_sentSomething);

  Future<void> _handleCapture() async {
    HapticFeedback.mediumImpact();

    final path = await _viewModel.capturePhoto();
    if (!mounted) return;

    // Quando `path` é nulo, `capturePhoto` já emitiu o motivo exato no
    // stream de mensagens — não há o que acrescentar aqui.
    if (path == null) return;

    try {
      final result = await _viewModel.analyzePhoto(path);
      if (!mounted) return;

      if (result == null) {
        _showMessage('Não foi possível analisar a foto.', isError: true);
        return;
      }

      _showMessage(
        'Rosto analisado em ${result.processingTime.inMilliseconds} ms. '
        'Enviando...',
      );

      await _submit();
    } on FaceAnalysisException catch (e) {
      // Mensagem em português já vem pronta no enum, junto da constante.
      if (!mounted) return;
      _showMessage(e.failure.userMessage, isError: true);
    } finally {
      // A imagem nunca é enviada (é o princípio central do projeto) e a
      // análise já terminou, então o arquivo temporário do plugin não tem
      // mais uso — inclusive num reenvio, que usa só o payload já medido.
      await _deleteTempFile(path);
    }
  }

  /// Envia a captura analisada. Em caso de erro, oferece reenvio: o
  /// `client_capture_id` é o mesmo e o backend resolve o reenvio por
  /// `get_or_create`, então tentar de novo é seguro e não duplica.
  Future<void> _submit() async {
    final sent = await _viewModel.submitLastResult();
    if (!mounted) return;

    if (sent) {
      _sentSomething = true;
      _showMessage('Captura enviada.');

      // Volta para a home, que recarrega o histórico.
      _close();
      return;
    }

    final failure = _viewModel.submitError?.failure;
    _showMessage(
      failure?.userMessage ?? 'Não foi possível enviar a captura.',
      isError: true,
      action: SnackBarAction(
        label: 'Tentar de novo',
        textColor: AppColors.textPrimary,
        onPressed: () {
          if (_viewModel.hasPendingCapture) _submit();
        },
      ),
    );
  }

  Future<void> _deleteTempFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // Arquivo de cache do plugin: não conseguir apagar não é problema do
      // usuário e não invalida a captura.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // Sem AppBar padrão — header customizado
      body: SafeArea(
        child: StreamBuilder<CameraMessage>(
          stream: _messages,
          builder: (context, snapshot) {
            // O stream carrega avisos pontuais do ViewModel. Mostrar o
            // SnackBar durante o build não é permitido, então vai para
            // depois do frame.
            final message = snapshot.data;
            if (message != null &&
                snapshot.connectionState == ConnectionState.active) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _showMessage(message.text, isError: message.isError);
              });
            }

            return ListenableBuilder(
              listenable: _viewModel,
              builder: (context, _) {
                final isBusy =
                    _viewModel.isAnalyzing || _viewModel.isSubmitting;

                return Stack(
                  children: [
                    Column(
                      children: [
                        CameraHeader(onBack: _close),

                        Expanded(
                          child: CameraPreviewArea(
                            viewModel: _viewModel,
                            // Opção B: preenche o card inteiro, sem as faixas preta.
                            fillArea: true,
                          ),
                        ),

                        // ── 3. CONTROLES ───────────────────────────────
                        CameraControlsBar(
                          isCapturing: _viewModel.isCapturing || isBusy,
                          isFlashOn: _viewModel.isFlashOn,
                          onCapture: _handleCapture,
                          onFlipCamera: _viewModel.flipCamera,
                          onToggleFlash: _viewModel.toggleFlash,
                        ),

                        const SizedBox(height: 16),
                      ],
                    ),

                    if (isBusy)
                      _BusyOverlay(
                        label: _viewModel.isSubmitting
                            ? 'Enviando captura...'
                            : 'Analisando o rosto...',
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BusyOverlay extends StatelessWidget {
  const _BusyOverlay({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black54,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: AppColors.accent),
            const SizedBox(height: 16),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
