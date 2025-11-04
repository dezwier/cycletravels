import 'package:flutter/material.dart';
import '../../core/themes/app_theme.dart';

class StoriesPage extends StatelessWidget {
  const StoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.book, size: 80, color: AppTheme.darkGreen),
            SizedBox(height: 16),
            Text(
              'Travel Stories',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('Read inspiring travel blogposts'),
          ],
        ),
    );
  }
}

