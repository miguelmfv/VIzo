class ApiEndpoints {
  const ApiEndpoints._();

  static const String baseUrl = '/api/v1/';

  static const String enviarMeasurement = '${baseUrl}measurement/';
  static const String receberMeasurements = '${baseUrl}measurement/';
  static const String deletarMeasurements = '${baseUrl}measurement/';

  /// Busca um measurement específico pelo uuid.
  ///
  /// Antes era uma `const` com `'...?uuid={uuid}/'` — uma string literal,
  /// sem interpolação real, então `{uuid}` nunca era substituído pelo
  /// valor de verdade. Virou metodo pra isso funcionar.
  static String receberMeasurement(String uuid) =>
      '${baseUrl}measurement/?uuid=$uuid/';
}
