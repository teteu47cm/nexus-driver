/// URL da API Nexus (override em build: --dart-define=NEXUS_API_URL=...).
class ApiConfig {
  static const String defaultBaseUrl = 'http://127.0.0.1:3847';

  static const String baseUrl = String.fromEnvironment(
    'NEXUS_API_URL',
    defaultValue: defaultBaseUrl,
  );

  static String get adminUrl => '$baseUrl/admin/';
}
