import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart' hide accountErrorMessage;

import '../core/themes/app_theme.dart';
import '../shared/services/account_service.dart';
import '../shared/services/auth_service.dart';
import '../shared/services/profile_api_service.dart';
import '../widgets/brand_logo.dart';
import 'web_map_store.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Sign in or create an account: the shared screen (lfd_account `SignInView`,
/// learnfromdata shared/account/SPEC.md) in a dialog.
Future<void> showSignInDialog(BuildContext context) {
  Future<void> saveUsername(String username) async {
    final id = AuthService.userId;
    if (id == null) return;
    await ProfileApiService().updateProfile(profileId: id, user: username);
  }

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SignInView(
          account: AccountService.controller,
          saveUsername: saveUsername,
          errorMessage: accountErrorMessage,
          onError: (m) => _say(context, m),
          onNotice: (m) => _say(context, m),
          onSignedIn: () => Navigator.of(dialogContext).pop(),
          header: const BrandLogo(size: 64),
          maxWidth: 420,
        ),
      ),
    ),
  );
}

/// GPX files or zips of them, uploaded one by one to POST /activities/upload.
Future<void> uploadRides(BuildContext context, WebMapStore store) async {
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['gpx', 'zip'],
    allowMultiple: true,
    withData: true,
  );
  if (picked == null || picked.files.isEmpty || !context.mounted) return;
  var imported = 0, duplicates = 0, failed = 0;
  _say(context, 'Uploading ${picked.files.length} ${picked.files.length == 1 ? 'file' : 'files'}…');
  for (final file in picked.files) {
    final bytes = file.bytes;
    if (bytes == null) {
      failed++;
      continue;
    }
    try {
      final result = await store.upload(file.name, bytes);
      imported += (result['imported'] as num?)?.toInt() ?? 0;
      duplicates += (result['duplicates'] as num?)?.toInt() ?? 0;
      failed += (result['failed'] as num?)?.toInt() ?? 0;
    } catch (e) {
      failed++;
      if (context.mounted) _say(context, accountErrorMessage(e));
    }
  }
  if (!context.mounted) return;
  final parts = [
    '$imported ${imported == 1 ? 'ride' : 'rides'} added',
    if (duplicates > 0) '$duplicates already there',
    if (failed > 0) '$failed failed',
  ];
  _say(context, parts.join(', '));
  if (imported > 0) await store.load();
}

/// Top right: Sign in, or Upload rides and the account menu.
class WebAccountBar extends StatelessWidget {
  const WebAccountBar({super.key, required this.store});

  final WebMapStore store;

  @override
  Widget build(BuildContext context) {
    if (store.isExample) {
      if (!AccountService.available) return const SizedBox.shrink();
      return FilledButton.icon(
        onPressed: () => showSignInDialog(context),
        icon: const Icon(Icons.login),
        label: const Text('Sign in'),
      );
    }
    final name = AuthService.profile?['user']?.toString() ?? 'Account';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          onPressed: () => uploadRides(context, store),
          icon: const Icon(Icons.upload_file),
          label: const Text('Upload rides'),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: name,
          onSelected: (value) async {
            if (value == 'out') await AccountService.signOut();
          },
          itemBuilder: (_) => [
            PopupMenuItem(enabled: false, child: Text(name)),
            const PopupMenuItem(value: 'out', child: Text('Sign out')),
          ],
          child: CircleAvatar(
            backgroundColor: AppTheme.darkGreen,
            foregroundColor: Colors.white,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
          ),
        ),
      ],
    );
  }
}
