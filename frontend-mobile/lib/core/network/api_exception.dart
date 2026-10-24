enum ApiFailure {
  noConnection('Sem conexão com o servidor. Verifique sua internet.'),
  timeout('O servidor demorou para responder. Tente novamente.'),
  unauthorized('Sessão inválida. Faça login novamente.'),
  validation('O servidor recusou os dados enviados.'),
  server('Erro no servidor. Tente novamente em instantes.'),
  unknown('Algo deu errado. Tente novamente.');

  const ApiFailure(this.userMessage);
  final String userMessage;
}

class ApiException implements Exception{
  const ApiException(this.failure, {this.statusCode, this.details});

  final ApiFailure failure;
  final int? statusCode;
  final Object? details;

  @override
  String toString() => 'ApiException(${failure.name}, status=$statusCode, details=$details)';

}