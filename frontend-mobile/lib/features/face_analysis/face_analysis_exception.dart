enum FaceAnalysisFailure {
  noFaceDetected('Não encontramos um rosto. Centralize-se no guia, com boa iluminação.'),
  poorPose('Mantenha o rosto reto, olhando para a câmera.'),
  incompleteData('Não foi possível medir o rosto. Deixe-o totalmente visível.'),
  detectorError('Falha ao analisar a imagem. Tente novamente.'),
  moreThanOneFace('Mais de um rosto foi detectado. Por favor, tente novamente.');

  const FaceAnalysisFailure(this.userMessage);
  final String userMessage;
}

class FaceAnalysisException implements Exception {
  const FaceAnalysisException(this.failure, {this.details, this.cause});

  final FaceAnalysisFailure failure;
  final String? details; // para log/dev, não para o usuário
  final Object? cause;

  @override
  String toString() => 'FaceAnalysisException(${failure.name}, $details)';
}