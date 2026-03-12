import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

/// CameraViewModel — Camada de ViewModel (MVVM)
///
/// Responsável por gerenciar o estado da câmera,
/// abstraindo a lógica de negócio da UI.
///
/// Estende ChangeNotifier para integrar com ListenableBuilder / Provider.
class CameraViewModel extends ChangeNotifier {
  CameraController? _cameraController; // Descomente com pacote camera
  List<CameraDescription> _cameras = [];

  bool _isCameraReady = false;
  bool _isCapturing = false;
  bool _isFlashOn = false;
  bool _isFrontCamera = false;

  // Getters expostos para a UI
  CameraController? get cameraController => _cameraController;

  bool get isCameraReady => _isCameraReady;
  bool get isCapturing => _isCapturing;
  bool get isFlashOn => _isFlashOn;
  bool get isFrontCamera => _isFrontCamera;

  // ─── Inicialização ───────────────────────────────────────
  Future<void> initCamera() async {
    try {
      _cameras = await availableCameras();
      final description = _isFrontCamera
          ? _cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.front)
          : _cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back);
      _cameraController = CameraController(
        description,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await _cameraController!.initialize();
      _isCameraReady = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Erro ao inicializar câmera: $e');
    }

    // Simulação para o esboço:
    await Future.delayed(const Duration(milliseconds: 500));
    _isCameraReady = true;
    notifyListeners();
  }

  // ─── Capturar foto ───────────────────────────────────────
  Future<String?> capturePhoto() async {
    if (_isCapturing || !_isCameraReady) return null;

    _isCapturing = true;
    notifyListeners();

    try {
      final XFile image = await _cameraController!.takePicture();
      return image.path;

      // Simulação:
      await Future.delayed(const Duration(milliseconds: 300));
      return '/simulado/path/imagem.jpg';
    } catch (e) {
      debugPrint('Erro ao capturar foto: $e');
      return null;
    } finally {
      _isCapturing = false;
      notifyListeners();
    }
  }

  // ─── Trocar câmera ───────────────────────────────────────
  Future<void> flipCamera() async {
    _isCameraReady = false;
    _isFrontCamera = !_isFrontCamera;
    notifyListeners();

    disposeCamera();
    await initCamera();
  }

  // ─── Toggle Flash ────────────────────────────────────────
  Future<void> toggleFlash() async {
    _isFlashOn = !_isFlashOn;
    await _cameraController?.setFlashMode(
      _isFlashOn ? FlashMode.torch : FlashMode.off,
    );

    notifyListeners();
  }

  // ─── Liberar recursos ────────────────────────────────────
  void disposeCamera() {
    _cameraController?.dispose();
    _cameraController = null;
    _isCameraReady = false;
    notifyListeners();
  }

  @override
  void dispose() {
    disposeCamera();
    super.dispose();
  }
}