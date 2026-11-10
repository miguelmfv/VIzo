class ApiEndpoints {
  const ApiEndpoints._();

  static const String baseUrl = '/api/v1/';

  // ── Measurements ───────────────────────────────────────────
  static const String enviarMeasurement = '${baseUrl}measurement/';
  static const String receberMeasurements = '${baseUrl}measurement/';
  static const String deletarMeasurements = '${baseUrl}measurement/';

  /// Busca de um measurement específico.
  ///
  /// Antes existia aqui um `receberMeasurement(String uuid)` que montava a
  /// querystring na mão e produzia `?uuid=<uuid>/` — com a barra DENTRO do
  /// valor. No backend, `uuid.UUID("<uuid>/")` levanta `ValueError` e o
  /// viewset cai em `queryset.none()`, então a busca por UUID sempre
  /// devolvia lista vazia.
  ///
  /// O método foi removido em vez de corrigido: quem chama passa o uuid em
  /// `queryParameters` do Dio (ver `ApiMeasurementRepository`), que escapa o
  /// valor e elimina a classe de bug, não só este caso.
  static const String filtroUuid = 'uuid';

  // ── Autenticação ───────────────────────────────────────────
  //
  // Os endpoints de token ficam na RAIZ, fora de /api/v1/ (confirmado com o
  // backend: `core/urls.py` registra `token/` e `token/refresh/`).
  static const String login = '/token/';
  static const String refreshToken = '/token/refresh/';

  /// Cadastro de usuário — este, sim, está sob /api/v1/ (AllowAny).
  static const String cadastro = '${baseUrl}user/';
}
