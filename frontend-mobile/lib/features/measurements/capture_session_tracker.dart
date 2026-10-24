

import 'package:uuid/uuid.dart';

import '../face_analysis/face_analysis_exception.dart';

class CaptureSessionMeta {
  const CaptureSessionMeta({
    required this.sessionId,
    required this.attempts,
    required this.failures,
    required this.elapsedMs,
  });

  final String sessionId;
  final int attempts; // fotos tiradas na mesma sessão
  final Map<String, int> failures; // quantidade de erros detectados
  final int? elapsedMs; // da camera pronta até o envio

  Map<String, dynamic> toJson() => {
    'session_id': sessionId,
    'attempts': attempts,
    'failures': failures,
    'elapsed_ms': elapsedMs,
  };
}

class CaptureSessionTracker {
  final String _sessionId = const Uuid().v4();
  DateTime? _cameraReadyAt;
  int _attempts = 0;
  final Map<String, int> _failures = {};

  void markCameraReady() => _cameraReadyAt ??= DateTime.now();

  void markAttempt() => _attempts++;

  void recordFailure(FaceAnalysisFailure failure) =>
      _failures.update(failure.name, (count) => count + 1, ifAbsent: () => 1);

  CaptureSessionMeta snapshot() => CaptureSessionMeta(
    sessionId: _sessionId,
    attempts: _attempts,
    failures: Map.unmodifiable(_failures),
    elapsedMs: _cameraReadyAt == null
        ? null
        : DateTime.now().difference(_cameraReadyAt!).inMilliseconds,
  );
}