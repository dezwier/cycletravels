import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:lfd_app_update/lfd_app_update.dart';
import 'package:lfd_errors/lfd_errors.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'core/config/map_config.dart';
import 'core/themes/app_theme.dart';
import 'features/health/apple_health_collector.dart';
import 'features/health/apple_health_kit.dart';
import 'shared/services/account_service.dart';
import 'shared/services/auth_service.dart';
import 'shared/services/base_api_service.dart';
import 'shared/services/theme_service.dart';
import 'shell/app_shell.dart';

/// Crash reporting (shared lfd_errors): the cycletravels-flutter Sentry project.
const _sentryDsn =
    'https://6744601295c536aa0a720e1209c46c65@o4510934646587392.ingest.de.sentry.io/4512547643850832';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appleHealthCollectorFactory = () => HealthKitAppleHealthCollector();
  await AuthService.init();
  await AccountService.init();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await _configureMapboxAccessToken();
  final appUpdate = AppUpdate(
    fetchPolicy: _fetchAppVersion,
    // Set once Cycle Travels is in the App Store: https://apps.apple.com/app/id…
    appStoreUrl: null,
  )..start();
  await LfdErrors.run(MyApp(appUpdate: appUpdate), dsn: _sentryDsn);
}

/// GET /config/app-version (learnfromdata shared/app_update/SPEC.md).
Future<Object?> _fetchAppVersion() async {
  final response = await http
      .get(Uri.parse('${BaseApiService.baseUrl}/config/app-version'))
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) return null;
  return jsonDecode(response.body);
}

/// [MapboxOptions.setAccessToken] is fire-and-forget async. Wait until the
/// native side actually has the token before any MapWidget is created.
Future<void> _configureMapboxAccessToken() async {
  if (!MapConfig.hasMapboxAccessToken) {
    if (kDebugMode) {
      debugPrint(
        'Mapbox: MAPBOX_ACCESS_TOKEN not set — pass '
        '--dart-define-from-file=.dart_defines.json',
      );
    }
    return;
  }
  final token = MapConfig.mapboxAccessToken;
  MapboxOptions.setAccessToken(token);
  for (var i = 0; i < 40; i++) {
    try {
      final current = await MapboxOptions.getAccessToken();
      if (current == token) {
        if (kDebugMode) {
          debugPrint('Mapbox: access token ready (len=${token.length})');
        }
        return;
      }
    } catch (_) {
      // Platform channel may not be ready yet on the first ticks.
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  if (kDebugMode) {
    debugPrint('Mapbox: timed out waiting for access token acknowledgement');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.appUpdate});

  /// Blocks the app while this version is too old; null in tests.
  final AppUpdate? appUpdate;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final ThemeService _themeService = ThemeService();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeService,
      builder: (context, child) {
        return MaterialApp(
          title: 'CycleTravels',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: _themeService.themeMode,
          builder: (context, child) {
            final update = widget.appUpdate;
            if (update == null) return child!;
            return AppUpdateGate(update: update, child: child!);
          },
          home: AppShell(themeService: _themeService),
        );
      },
    );
  }
}
