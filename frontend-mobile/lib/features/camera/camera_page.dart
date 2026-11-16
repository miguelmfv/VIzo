import 'dart:io';

import 'package:face_app/features/camera/widgets/camera_header.dart';
import 'package:face_app/features/camera/widgets/camera_preview_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/themes/app_theme.dart';
import '../../shared/widgets/app_alert.dart';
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

  /// Popup central aberto por esta tela, quando houver.
  ///
  /// O `Overlay` do `Navigator` fica **acima** das rotas, logo um aviso
  /// aberto aqui NÃO morre quando a tela sai da pilha: ele ficaria
  /// flutuando sobre a home. Por isso a tela guarda o handle e o descarta
  /// ao sair.
  AppAlertHandle? _alert;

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
    // Cobre também a saída pelo botão de voltar do sistema, que fecha a
    // rota sem passar pelo _close().
    _alert?.dismiss();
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

  /// Mostra um aviso no popup central (D-26). O `SnackBar` saiu desta tela.
  ///
  /// `duration: null` significa sem anel e sem contagem: o aviso fica até o
  /// usuário agir. É o caso da D-29, a falha de envio.
  ///
  /// Um `show` novo substitui o aviso anterior — o mesmo efeito que o
  /// `hideCurrentSnackBar()` tinha aqui antes.
  void _showMessage(
    String text, {
    AppAlertKind kind = AppAlertKind.info,
    Duration? duration = AppAlert.defaultDuration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    // A guarda tem de ficar: o aviso do stream chega por
    // `addPostFrameCallback`, e `AppAlert.show` precisa de um `context` vivo
    // para encontrar o `Overlay`.
    if (!mounted) return;

    _alert = AppAlert.show(
      context,
      text,
      kind: kind,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  void _close() {
    // Ver o dartdoc de `_alert`: sem isto, um aviso aberto sobreviveria ao
    // `pop` e apareceria por cima da home.
    _alert?.dismiss();
    Navigator.of(context).pop(_sentSomething);
  }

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
        _showMessage(
          'Não foi possível analisar a foto.',
          kind: AppAlertKind.error,
        );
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
      _showMessage(e.failure.userMessage, kind: AppAlertKind.error);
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

      // D-30: o aviso de sucesso fica ~1,5 s na tela e SÓ DEPOIS a tela
      // fecha. Antes o `_close()` era imediato e o aviso nem aparecia.
      const visible = Duration(milliseconds: 1500);
      _showMessage(
        'Captura enviada.',
        kind: AppAlertKind.success,
        duration: visible,
      );
      await Future<void>.delayed(visible);
      if (!mounted) return;

      // Antes o fecho era imediato e nada podia acontecer no meio. Agora há
      // 1,5 s de janela: um toque dispensa o aviso (D-27) e libera o botão,
      // então o usuário pode ter começado outra captura nesse intervalo.
      // Fechar a tela por baixo dele seria pior que adiar o fecho — quando a
      // próxima captura terminar, este mesmo caminho fecha, e o
      // `_sentSomething` já está `true`.
      if (_viewModel.isCapturing ||
          _viewModel.isAnalyzing ||
          _viewModel.isSubmitting) {
        return;
      }

      // Volta para a home, que recarrega o histórico.
      _close();
      return;
    }

    final failure = _viewModel.submitError?.failure;
    _showMessage(
      failure?.userMessage ?? 'Não foi possível enviar a captura.',
      kind: AppAlertKind.error,
      // D-29: sem anel e sem contagem. Perder este botão num timeout de 5 s
      // seria perder uma medição que já foi feita.
      duration: null,
      actionLabel: 'Tentar de novo',
      onAction: () {
        if (_viewModel.hasPendingCapture) {
          // `_submit` mostra o próximo aviso, que substitui este.
          _submit();
        } else {
          // Sem payload pendente não há o que reenviar. Como este aviso não
          // tem timer, um botão inerte deixaria o popup preso na tela — o
          // `SnackBarAction` antigo fechava o aviso ao ser tocado.
          _alert?.dismiss();
        }
      },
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
            // O stream carrega avisos pontuais do ViewModel. Nem o
            // `SnackBar` antigo nem o popup podem ser inseridos durante o
            // build, então o aviso vai para depois do frame. As linhas
            // abaixo ficam como estavam: mudou o destino do aviso, não o
            // caminho por onde ele chega.
            final message = snapshot.data;
            if (message != null &&
                snapshot.connectionState == ConnectionState.active) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _showMessage(
                  message.text,
                  kind: message.isError
                      ? AppAlertKind.error
                      : AppAlertKind.info,
                );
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
