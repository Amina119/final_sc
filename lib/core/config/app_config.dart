/// Environment configuration injected at build time with
/// `--dart-define-from-file=config/<env>.json` (see README).
/// No secrets live here: only the public API base URL and flags.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.baseUrl,
    required this.useMock,
  });

  factory AppConfig.fromEnvironment() {
    const environment = String.fromEnvironment('ENV', defaultValue: 'dev');
    const baseUrl = String.fromEnvironment('BASE_URL');
    const useMock = bool.fromEnvironment('USE_MOCK', defaultValue: true);
    return AppConfig(
      environment: environment,
      baseUrl: baseUrl,
      // Without a BASE_URL the app can only run on mock data.
      useMock: useMock || baseUrl.isEmpty,
    );
  }

  final String environment;
  final String baseUrl;
  final bool useMock;

  bool get isProduction => environment == 'prod';

  String get apiBaseUrl {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return '$base/api/v1';
  }
}
