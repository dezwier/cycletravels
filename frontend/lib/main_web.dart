import 'package:flutter/material.dart';

import 'core/themes/app_theme.dart';
import 'shared/services/account_service.dart';
import 'shared/services/auth_service.dart';
import 'web_app/web_home.dart';

/// The web app (`flutter build web -t lib/main_web.dart`): every ride on one
/// map, with the same backend, account and travels as the phone app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.init();
  await AccountService.init();
  runApp(const CycleTravelsWeb());
}

class CycleTravelsWeb extends StatelessWidget {
  const CycleTravelsWeb({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cycle Travels',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const WebHome(),
    );
  }
}
