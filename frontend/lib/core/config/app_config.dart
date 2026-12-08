class AppConfig {
  /// The API this build talks to: production unless the build passes another
  /// (`make run-app` passes staging, `--dart-define=API_BASE_URL=http://localhost:8000`
  /// a local backend; learnfromdata shared/deploy/README.md, "Backend").
  static const String railwayBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://cycletravels-production.up.railway.app',
  );

  static String get baseUrl => '$railwayBaseUrl/api/v1';
}
