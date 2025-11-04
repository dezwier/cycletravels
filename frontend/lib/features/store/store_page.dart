import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';

class StorePage extends StatelessWidget {
  const StorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.store, size: 80, color: AppTheme.darkGreen),
            SizedBox(height: 16),
            Text(
              'Store',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('Browse gear and experiences'),
          ],
        ),
    );
  }
}

