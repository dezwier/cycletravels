import 'package:flutter/material.dart';

import '../../shell/overlay_bottom_chrome.dart';
import '../../widgets/overlay_chrome_button.dart';

/// Settings / Save / Close strip while the live-map route builder is open.
class RouteBuilderChrome extends StatelessWidget {
  const RouteBuilderChrome({
    super.key,
    required this.onSettings,
    required this.onSave,
    required this.onClose,
  });

  final VoidCallback onSettings;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return OverlayBottomChrome(
      actions: [
        OverlayChromeButton(
          heroTag: 'builder_settings',
          onPressed: onSettings,
          icon: Icons.settings_rounded,
          label: 'Settings',
          tooltip: 'Settings',
        ),
        OverlayChromeButton(
          heroTag: 'builder_save',
          onPressed: onSave,
          icon: Icons.check_rounded,
          label: 'Save',
          tooltip: 'Save',
        ),
        OverlayChromeButton(
          heroTag: 'builder_close',
          onPressed: onClose,
          icon: Icons.close_rounded,
          label: 'Close',
          tooltip: 'Close',
        ),
      ],
    );
  }
}
