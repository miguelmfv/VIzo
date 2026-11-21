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

  // -- Recomendacao -------------------------------------------

  /// Recomendacao de uma medicao, buscada pelo MESMO `client_capture_id` da
  /// medicao (`?uuid=<client_capture_id>`), e nao pelo `recommendation_uuid`.
  ///
  /// E um `ReadOnlyModelViewSet` registrado no `DefaultRouter`, entao o
  /// `?uuid=` cai na acao LIST -- e a LIST e paginada: `core/settings.py`
  /// define `LimitOffsetPagination` com `PAGE_SIZE = 100` GLOBALMENTE. A
  /// resposta real e o envelope `{count, next, previous, results: [...]}`, e
  /// NAO o objeto unico. Quem consumir precisa desembrulhar: o
  /// `ApiMeasurementRepository` ja tem `_extractList` para isso, e e para
  /// reusar aquele, nao escrever um segundo extrator.
  static const String receberRecomendacao =
      '${baseUrl}recommendation-measurement/';

  // ── Autenticação ───────────────────────────────────────────
  //
  // Os endpoints de token ficam na RAIZ, fora de /api/v1/ (confirmado com o
  // backend: `core/urls.py` registra `token/` e `token/refresh/`).
  static const String login = '/token/';
  static const String refreshToken = '/token/refresh/';

  /// Cadastro de usuário — este, sim, está sob /api/v1/ (AllowAny).
  static const String cadastro = '${baseUrl}user/';
}
