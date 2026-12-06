import 'package:flutter/material.dart';

import '../../theme/map_chrome_decorations.dart';
import '../../theme/map_chrome_theme.dart';

/// A centred note on a parchment panel, filling a list slot (sign-in prompts, empty lists).
class ParchmentMessage extends StatelessWidget {
  const ParchmentMessage({super.key, required this.bottom, required this.text});

  /// Bottom padding, clearing the map chrome.
  final double bottom;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(24, 48, 24, bottom),
      children: [
        DecoratedBox(
          decoration: MapChromeDecorations.parchmentPanel(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: MapChromeTheme.brownText,
                fontSize: 15,
                height: 1.35,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
