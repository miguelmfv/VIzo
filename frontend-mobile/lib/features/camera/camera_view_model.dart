import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:face_app/core/di/app_dependencies.dart';
import 'package:face_app/core/network/api_exception.dart';
import 'package:face_app/features/face_analysis/face_analysis_exception.dart';
import 'package:face_app/features/measurements/capture_session_tracker.dart';
import 'package:face_app/data/repository/measurement_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:image/image.dart' as img;


import '../face_analysis/face_analysis_result.dart';
import '../face_analysis/face_detection_service.dart';
import '../measurements/capture_payload.dart';

/// Evento de aviso emitido pelo ViewModel para a UI exibir (SnackBar).
class CameraMessage {
  final String text;
  final bool isError;

  const CameraMessage(this.text, {this.isError = false});
}

class CameraViewModel extends ChangeNotifier with WidgetsBindingObserver {
  static const _tag = '[VIzoCamera]';

  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];

  final MeasurementRepository _repository =
    AppDependencies.instance.measurementsRepository;
  final CaptureSessionTracker _tracker = CaptureSessionTracker();

  bool _isCameraReady = false;
  bool _isCapturing = false;
  bool _isFlashOn = false;
  bool _isFrontCamera = true;

  // Controle interno
  bool _isInitializing = false;
  bool _disposed = false;
  bool _observing = false;
  bool _releasedByLifecycle = false;
  Future<void>? _releasing;
  String? _lastCameraError;

  String? _errorMessage;

  /// Avisos pontuais (foto capturada, falhas, permissões...).
  final StreamController<CameraMessage> _messages =
  StreamController<CameraMessage>.broadcast();

  // Getters expostos para a UI
  CameraController? get cameraController => _cameraController;

  bool get isCameraReady => _isCameraReady;
  bool get isCapturing => _isCapturing;
  bool get isFlashOn => _isFlashOn;
  bool get isFrontCamera => _isFrontCamera;
  String? get errorMessage => _errorMessage;
  Stream<CameraMessage> get messages => _messages.stream;

  String? _clientCaptureId;
  DateTime? _capturedAt;

  bool _isSubmitting = false;
  bool get isSubmitting => _isSubmitting;

  /// Conforme a decisão D-2, o POST não devolve nada aproveitável, então o
  /// que o ViewModel guarda é o FATO do envio, não um corpo de resposta.
  bool _isSubmitted = false;
  bool get isSubmitted => _isSubmitted;

  ApiException? _submitError;
  ApiException? get submitError => _submitError;

  /// Há uma captura analisada e ainda não enviada (ou cujo envio falhou)
  /// esperando por envio. A UI usa isto para oferecer "tentar de novo":
  /// o `client_capture_id` é o mesmo e o backend é idempotente
  /// (`get_or_create` por `user` + `client_capture_id`), então reenviar é
  /// seguro e não duplica a medição.
  bool get hasPendingCapture =>
      _lastResult != null && _clientCaptureId != null && !_isSubmitted;


  /// Chama o Serviço de Detecção Facial
  final FaceDetectionService _faceService;

  CameraViewModel({FaceDetectionService? faceService})
      : _faceService = faceService ?? FaceDetectionService();

  bool _isAnalyzing = false;
  bool get isAnalyzing => _isAnalyzing;

  FaceAnalysisResult? _lastResult;
  FaceAnalysisResult? get lastResult => _lastResult;

  // ─── Utilitários: log e avisos ───────────────────────────

  /// Log no console do Flutter. Só imprime em modo debug, para não deixar
  /// caminhos de arquivos de imagens nos logs de produção.
  void _log(
      String message, {
        bool isError = false,
        Object? exception,
        StackTrace? stack,
      }) {

    if (!kDebugMode) return;
    final level = isError ? 'ERRO' : 'INFO';
    debugPrint('$_tag[$level] $message');

    if (exception != null) {
      debugPrint('$_tag[$level] Exceção: $exception');
    }

    if (stack != null) {
      debugPrintStack(stackTrace: stack, label: _tag, maxFrames: 5);
    }
  }

  void _emit(String text, {bool isError = false}) {
    if (_disposed || _messages.isClosed) return;

    _messages.add(CameraMessage(text, isError: isError));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Registra a falha, guarda o erro para a UI e avisa o usuário.
  void _fail(
      String userMessage, {
        String? logMessage,
        Object? exception,
        StackTrace? stack,
      }) {

    _log(logMessage ?? userMessage,
        isError: true, exception: exception, stack: stack);

    _errorMessage = userMessage;
    _cameraController = null;
    _isCameraReady = false;
    _emit(userMessage, isError: true);
  }

  String _messageForCameraException(CameraException e) {
    switch (e.code) {
      case 'CameraAccessDenied':
        return 'Permissão de câmera negada.';

      case 'CameraAccessDeniedWithoutPrompt':
        return 'Permissão negada. Habilite a câmera nos Ajustes do aparelho.';

      case 'CameraAccessRestricted':
        return 'O acesso à câmera está restrito neste aparelho.';

      default:
        return 'Erro de câmera (${e.code}).';
    }
  }

  Future<FaceAnalysisResult?> analyzePhoto(String path) async {
    _tracker.markAttempt();
    _isAnalyzing = true;
    _lastResult = null;
    _isSubmitted = false;
    _submitError = null;
    notifyListeners();

    try {
      _lastResult = await _faceService.analyze(path);
      _clientCaptureId = const Uuid().v4();
      _capturedAt = DateTime.now();
      return _lastResult;

    } on FaceAnalysisException catch (e) {
      _tracker.recordFailure(e.failure);
      rethrow;

    } finally {
      _isAnalyzing = false;
      notifyListeners();
    }
  }

  CameraDescription? _findCamera({required bool front}) {
    final direction =
    front ? CameraLensDirection.front : CameraLensDirection.back;

    final candidates =
    _cameras.where((c) => c.lensDirection == direction).toList();
    if (candidates.isEmpty) return null;

    // Prefere a lente principal (wide) quando o plugin informa o tipo.
    for (final camera in candidates) {
      if (camera.lensType == CameraLensType.wide) return camera;
    }

    return candidates.first;
  }

  // ─── Inicialização ───────────────────────────────────────
  Future<void> initCamera() async {
    if (_isInitializing || _disposed) return;
    _isInitializing = true;
    _errorMessage = null;
    _lastCameraError = null;
    _notify();

    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }

    CameraController? controller;
    try {
      // Garante que uma câmera anterior seja liberada antes de abrir outra.
      await _releaseController();

      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
        _log('Câmeras encontradas: ${_cameras.length} '
            '(${_cameras.map((c) => c.lensDirection.name).join(', ')})');
      }

      if (_cameras.isEmpty) {
        _fail('Nenhuma câmera encontrada neste aparelho.');
        return;
      }

      var description = _findCamera(front: _isFrontCamera);
      if (description == null) {
        // O aparelho não tem a câmera pedida: usa a que existir.
        description = _cameras.first;
        _isFrontCamera = description.lensDirection == CameraLensDirection.front;
        _emit(
          'Câmera indisponível; usando a ${_isFrontCamera ? 'frontal' : 'traseira'}.',
          isError: true,
        );
      }

      _log('Iniciando câmera ${description.lensDirection.name}...');
      controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();

      if (_disposed) {
        await controller.dispose();
        return;
      }

      controller.addListener(_onControllerChanged);
      _cameraController = controller;
      _isFlashOn = false;
      _isCameraReady = true;

      _tracker.markCameraReady();

      final size = controller.value.previewSize;

      _log('Câmera pronta: ${description.lensDirection.name}, '
          'preview ${size?.width.toInt()}x${size?.height.toInt()}');

    } on CameraException catch (e, s) {

      await _disposeQuietly(controller);

      _fail(
        _messageForCameraException(e),
        logMessage: 'Falha ao iniciar câmera: ${e.code} - ${e.description}',
        stack: s,
      );

    } catch (e, s) {
      await _disposeQuietly(controller);
      _fail(
        'Erro inesperado ao abrir a câmera.',
        exception: e,
        stack: s,
      );

    } finally {
      _isInitializing = false;
      _notify();
    }
  }

  // ─── Captura ─────────────────────────────────────────────
  Future<String?> capturePhoto() async {
    if (_isCapturing) return null;

    final controller = _cameraController;
    if (!_isCameraReady ||
        controller == null ||
        !controller.value.isInitialized) {
      _log('Captura ignorada: câmera ainda não está pronta.', isError: true);
      _emit('A câmera ainda não está pronta.', isError: true);
      return null;
    }

    _isCapturing = true;
    _notify();

    try {
      final XFile image = await controller.takePicture();
      final bytes = await _logCapture(image, controller);

      final sizeText =
      bytes == null ? '' : ' (${(bytes / 1024).toStringAsFixed(0)} KB)';
      _emit('Foto capturada$sizeText');
      final resizedFile = await resizeToStandard(File(image.path));

      return resizedFile.path;
    } on CameraException catch (e, s) {
      _log('Falha ao capturar: ${e.code} - ${e.description}',
          isError: true, stack: s);
      _emit('Falha ao capturar a foto (${e.code}).', isError: true);
      return null;
    } catch (e, s) {
      _log('Erro inesperado na captura.',
          isError: true, exception: e, stack: s);
      _emit('Erro inesperado ao capturar a foto.', isError: true);
      return null;
    } finally {
      _isCapturing = false;
      _notify();
    }
  }

  /// Registra os dados da foto no console. Retorna o tamanho em bytes
  /// (ou null se não foi possível ler). Uma falha aqui nunca invalida a captura.
  Future<int?> _logCapture(XFile image, CameraController controller) async {
    int? bytes;
    String dimensions = 'não medido (fora do modo debug)';

    try {
      final file = File(image.path);
      bytes = await file.length();

      if (kDebugMode) {
        final decoded = await decodeImageFromList(await file.readAsBytes());
        dimensions = '${decoded.width}x${decoded.height} px';
        decoded.dispose();
      }
    } catch (e) {
      _log('Não foi possível ler os dados da imagem.',
          isError: true, exception: e);
    }

    final sizeText =
    bytes == null ? 'indisponível' : '${(bytes / 1024).toStringAsFixed(0)} KB';

    _log('Foto capturada\n'
        '  Caminho (cache do plugin): ${image.path}\n'
        '  Tamanho: $sizeText\n'
        '  Dimensões: $dimensions\n'
        '  Câmera: ${controller.description.lensDirection.name}');

    return bytes;
  }

  // ─── Câmera frontal/traseira e flash ─────────────────────
  Future<void> flipCamera() async {
    if (_isInitializing || _isCapturing) return;

    final target = !_isFrontCamera;

    if (_cameras.isNotEmpty && _findCamera(front: target) == null) {
      final name = target ? 'frontal' : 'traseira';
      _log('Troca ignorada: o aparelho não tem câmera $name.', isError: true);
      _emit('Este aparelho não tem câmera $name.', isError: true);
      return;
    }

    _isFrontCamera = target;
    await _releaseController();
    await initCamera();
  }

  Future<void> toggleFlash() async {
    final controller = _cameraController;
    if (controller == null || !_isCameraReady || _isCapturing) return;

    if (_isFrontCamera) {
      _log('Flash ignorado: indisponível na câmera frontal.', isError: true);
      _emit('Flash indisponível na câmera frontal.', isError: true);
      return;
    }

    final newState = !_isFlashOn;
    try {
      await controller.setFlashMode(
        newState ? FlashMode.torch : FlashMode.off,
      );
      _isFlashOn = newState;
      _log('Flash ${newState ? 'ligado' : 'desligado'}.');
    } on CameraException catch (e, s) {
      _log('Falha ao alterar o flash: ${e.code} - ${e.description}',
          isError: true, stack: s);
      _emit('Não foi possível alterar o flash.', isError: true);
    }

    _notify();
  }

  /// Erros que acontecem com a câmera já aberta (ex.: outro app tomou a câmera).
  void _onControllerChanged() {
    final value = _cameraController?.value;
    if (value == null || !value.hasError) return;

    final description = value.errorDescription;
    if (description == _lastCameraError) return; // evita avisos repetidos
    _lastCameraError = description;

    _log('Erro na câmera: $description', isError: true);
    _emit('A câmera encontrou um problema.', isError: true);
  }

  // ─── Ciclo de vida do app ────────────────────────────────
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Durante a abertura da câmera (ex.: diálogo de permissão) o app fica
    // "inactive" por um instante. Nesse caso não mexemos em nada.
    if (_isInitializing || _isCapturing) return;

    if (state == AppLifecycleState.inactive && _cameraController != null) {
      _log('App inativo: liberando a câmera.');
      _releasedByLifecycle = true;
      unawaited(_releaseController());
    } else if (state == AppLifecycleState.resumed && _releasedByLifecycle) {
      _releasedByLifecycle = false;
      _log('App retomado: reabrindo a câmera.');
      unawaited(initCamera());
    }
  }

  // ─── Liberação de recursos ───────────────────────────────

  /// Libera a câmera com segurança: primeiro tira o controller da UI
  /// (notifyListeners), espera o próximo frame para o CameraPreview sair da
  /// árvore e só então chama dispose().
  Future<void> disposeCamera() => _releaseController();

  Future<void> _releaseController() {
    return _releasing ??=
        _doRelease().whenComplete(() => _releasing = null);
  }

  Future<void> _doRelease() async {
    final controller = _cameraController;
    if (controller == null) return;

    controller.removeListener(_onControllerChanged);
    _cameraController = null;
    _isCameraReady = false;
    _isFlashOn = false;
    _notify();

    // Espera a UI parar de usar o controller (com limite, para não travar
    // caso o app esteja em segundo plano e não haja frames).
    await WidgetsBinding.instance.endOfFrame
        .timeout(const Duration(milliseconds: 300), onTimeout: () {});

    try {
      await controller.dispose();
      _log('Câmera liberada.');
    } catch (e, s) {
      _log('Falha ao liberar a câmera.',
          isError: true, exception: e, stack: s);
    }
  }

  Future<void> _disposeQuietly(CameraController? controller) async {
    try {
      await controller?.dispose();
    } catch (_) {}
  }

  Future<File> resizeToStandard(File original, {int maxWidth = 1280, int maxHeight = 720}) async {
    final bytes = await original.readAsBytes();
    final decoded = img.decodeImage(bytes)!;

    // calcula o fator de escala respeitando os dois limites
    final scale = [
      maxWidth / decoded.width,
      maxHeight / decoded.height,
    ].reduce((a, b) => a < b ? a : b);

    final resized = scale < 1
        ? img.copyResize(
      decoded,
      width: (decoded.width * scale).round(),
      height: (decoded.height * scale).round(),
    )
        : decoded; // já está dentro do limite, não aumenta

    final newBytes = img.encodeJpg(resized, quality: 90);
    final newFile = await original.writeAsBytes(newBytes);
    return newFile;
  }

  @override
  void dispose() {
    _disposed = true;
    _faceService.dispose();
    if (_observing) WidgetsBinding.instance.removeObserver(this);

    final controller = _cameraController;
    controller?.removeListener(_onControllerChanged);
    _cameraController = null;
    _isCameraReady = false;
    if (controller != null) unawaited(controller.dispose());

    unawaited(_messages.close());
    super.dispose();
  }

  /// Envia a última captura analisada. Devolve `true` se o backend aceitou.
  ///
  /// Em caso de erro, a captura é MANTIDA (`_lastResult` e
  /// `_clientCaptureId` intactos) para que o usuário possa tentar de novo
  /// com o mesmo `client_capture_id` — o reenvio é idempotente no backend.
  ///
  /// O tratamento de erro é o do `ApiClient`: a `ApiException` sobe do
  /// repositório com o `ApiFailure` já classificado, e a mensagem de
  /// usuário vem de `ApiFailure.userMessage`. Nada é remontado aqui.
  Future<bool> submitLastResult() async {
    final result = _lastResult;
    final id = _clientCaptureId;
    final at = _capturedAt;
    if (result == null || id == null || at == null || _isSubmitting) {
      return false;
    }

    _isSubmitting = true;
    _submitError = null;
    notifyListeners();

    try {
      final payload = CapturePayload(
        clientCaptureId: id,
        capturedAt: at,
        app: await AppDependencies.instance.metadataProvider.load(),
        session: _tracker.snapshot(),
        lens: _isFrontCamera ? 'front' : 'back',
        flashEnabled: _isFlashOn,
        result: result,
      );

      await _repository.createMeasurement(payload);
      _isSubmitted = true;
      return true;
    } on ApiException catch (e) {
      _submitError = e;
      _log('Falha ao enviar a captura: $e', isError: true);
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }
}