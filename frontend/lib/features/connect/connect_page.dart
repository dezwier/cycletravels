import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';

class ConnectPage extends StatelessWidget {
  const ConnectPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people, size: 80, color: AppTheme.darkGreen),
            SizedBox(height: 16),
            Text(
              'Connect',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('Connect with fellow cyclists'),
          ],
        ),
    );
  }
}

