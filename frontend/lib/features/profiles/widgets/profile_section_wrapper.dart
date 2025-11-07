import 'package:flutter/material.dart';

/// A reusable wrapper for profile sections with a vertical title on the left
class ProfileSectionWrapper extends StatelessWidget {
  final String title;
  final Widget child;

  const ProfileSectionWrapper({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Vertical title
        Padding(
          padding: const EdgeInsets.only(right: 4.0, top: 8.0),
          child: RotatedBox(
            quarterTurns: -1,
            child: Text(
              title.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 2.0,
              ),
            ),
          ),
        ),
        // Content
        Expanded(child: child),
      ],
    );
  }
}

