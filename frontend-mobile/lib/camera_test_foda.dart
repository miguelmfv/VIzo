import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CameraTestFoda extends StatefulWidget {
  const CameraTestFoda({super.key});

  @override
  State<CameraTestFoda> createState() => _CameraTestFodaState();
}

class _CameraTestFodaState extends State<CameraTestFoda>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _cameraIndex = 0;

  String? _error;
  File? _lastPhoto;
  String _info = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setup();
  }

  Future<void> _setup() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() => _error = 'Nenhuma câmera encontrada.');
        return;
      }
      // Prefere a câmera frontal (selfie), que é o caso de uso do Vizo.
      final front = _cameras.indexWhere(
            (c) => c.lensDirection == CameraLensDirection.front,
      );
      _cameraIndex = front >= 0 ? front : 0;
      await _startCamera(_cameras[_cameraIndex]);
    } on CameraException catch (e) {
      setState(() => _error = 'Erro de câmera: ${e.code} - ${e.description}');
    }
  }

  Future<void> _startCamera(CameraDescription description) async {
    final old = _controller;
    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    _controller = controller;
    await old?.dispose();

    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() => _error = null);
    } on CameraException catch (e) {
      setState(() {
        _error = switch (e.code) {
          'CameraAccessDenied' => 'Permissão de câmera negada.',
          'CameraAccessDeniedWithoutPrompt' =>
          'Permissão negada. Habilite em Ajustes > Privacidade > Câmera.',
          'CameraAccessRestricted' => 'Acesso à câmera restrito no aparelho.',
          _ => 'Erro: ${e.code} - ${e.description}',
        };
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _startCamera(_cameras[_cameraIndex]);
  }

  Future<void> _takePicture() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture) {
      return;
    }

    try {
      final XFile shot = await controller.takePicture();

      // O takePicture já salva em cache. Aqui copiamos para uma pasta
      // própria do app, com nome controlado, só para testar o fluxo.
      final cacheDir = await getTemporaryDirectory();
      final targetDir = Directory(p.join(cacheDir.path, 'vizo_captures'));
      await targetDir.create(recursive: true);

      final name = 'face_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final saved = await File(shot.path).copy(p.join(targetDir.path, name));

      final bytes = await saved.length();
      setState(() {
        _lastPhoto = saved;
        _info = 'Caminho: ${saved.path}\n'
            'Tamanho: ${(bytes / 1024).toStringAsFixed(0)} KB\n'
            'Câmera: ${controller.description.lensDirection.name}\n'
            'Original (cache do plugin): ${shot.path}';
      });
      debugPrint(_info);
    } on CameraException catch (e) {
      setState(() => _error = 'Falha ao capturar: ${e.code}');
    }
  }

  // Libera a câmera quando o app vai para segundo plano e a reabre ao voltar.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera(controller.description);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Teste de câmera'),
        actions: [
          IconButton(
            icon: const Icon(Icons.cameraswitch),
            onPressed: _switchCamera,
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(_error!, textAlign: TextAlign.center),
      ))
          : Column(
        children: [
          Expanded(
            child: ready
                ? Center(
              child: AspectRatio(
                aspectRatio: 1 / controller.value.aspectRatio,
                child: CameraPreview(controller),
              ),
            )
                : const Center(child: CircularProgressIndicator()),
          ),
          if (_lastPhoto != null)
            SizedBox(height: 120, child: Image.file(_lastPhoto!)),
          if (_info.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(_info, style: const TextStyle(fontSize: 11)),
            ),
          const SizedBox(height: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: ready ? _takePicture : null,
        child: const Icon(Icons.camera_alt),
      ),
    );
  }
}