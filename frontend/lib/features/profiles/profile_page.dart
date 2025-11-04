import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/theme_service.dart';
import 'sign_in_page.dart';

class ProfilePage extends StatefulWidget {
  final ThemeService themeService;
  final VoidCallback? onAuthSuccess;

  const ProfilePage({
    super.key,
    required this.themeService,
    this.onAuthSuccess,
  });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  void _onAuthSuccess() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return SignInPage(
        onAuthSuccess: () {
          _onAuthSuccess();
          widget.onAuthSuccess?.call();
        },
      );
    }

    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.person, size: 80, color: AppTheme.darkGreen),
          SizedBox(height: 16),
          Text(
            'Your Profile',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 8),
          Text('View and edit your profile here'),
        ],
      ),
    );
  }
}

