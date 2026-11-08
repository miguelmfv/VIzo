class AppConfig {
  const AppConfig._();

  // Utiliza o --dart-define=API_BASE_URL=valor da api
  static const String apiBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://192.168.18.197:8000');

  // Utiliza o --dart-define=USE_FAKE_API=true
  static const bool useFakeApi = bool.fromEnvironment('USE_FAKE_API'); // utilizar quando não tem Backend

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 20);
}