import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_settings/lfd_settings.dart';

import '../../shared/services/auth_service.dart';

/// Profile settings on the shared [ProfileTab]: the avatar, username and
/// full name, then location and bio. The sheet owns the controllers and Save.
class SettingsProfileTab extends StatelessWidget {
  const SettingsProfileTab({
    super.key,
    required this.profile,
    required this.usernameController,
    required this.fullNameController,
    required this.locationController,
    required this.bioController,
    required this.avatar,
    required this.onAvatarChanged,
    this.usernameError,
    this.onUsernameChanged,
  });

  final Map<String, dynamic>? profile;
  final TextEditingController usernameController;
  final TextEditingController fullNameController;
  final TextEditingController locationController;
  final TextEditingController bioController;

  /// The picked avatar id (null: the rider's fallback); saved with the profile.
  final String? avatar;
  final ValueChanged<String> onAvatarChanged;
  final String? usernameError;
  final ValueChanged<String>? onUsernameChanged;

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return const _SignInHint(
        message: 'Sign in to edit your name, username, and avatar.',
      );
    }
    if (profile == null) {
      return const _SignInHint(message: 'Profile data is not available yet.');
    }

    final media = MediaQuery.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ProfileTab(
        avatar: avatar,
        avatarSeed: profile!['id'] ?? '',
        onAvatarChanged: onAvatarChanged,
        usernameController: usernameController,
        fullNameController: fullNameController,
        usernameError: usernameError,
        onUsernameChanged: onUsernameChanged,
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          24 + media.viewInsets.bottom + media.padding.bottom,
        ),
        extraFields: [
          TextField(
            controller: locationController,
            textInputAction: TextInputAction.next,
            decoration:
                SettingsFormStyles.fieldDecoration(
                  context,
                  labelText: 'Location',
                ).copyWith(
                  hintText: 'Enter your location',
                  prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                ),
          ),
          TextField(
            controller: bioController,
            maxLines: 5,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            decoration:
                SettingsFormStyles.fieldDecoration(
                  context,
                  labelText: 'Bio',
                ).copyWith(
                  hintText: 'Tell us about yourself',
                  alignLabelWithHint: true,
                ),
          ),
        ],
      ),
    );
  }
}

class _SignInHint extends StatelessWidget {
  const _SignInHint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}
