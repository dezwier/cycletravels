import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_settings/lfd_settings.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/profile_avatar_cache.dart';
import '../../widgets/brand_logo.dart';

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
    required this.isUploadingImage,
    required this.onPickImage,
    this.usernameError,
    this.onUsernameChanged,
  });

  final Map<String, dynamic>? profile;
  final TextEditingController usernameController;
  final TextEditingController fullNameController;
  final TextEditingController locationController;
  final TextEditingController bioController;
  final bool isUploadingImage;
  final VoidCallback onPickImage;
  final String? usernameError;
  final ValueChanged<String>? onUsernameChanged;

  Widget _avatar(String? imageUrl) {
    return GestureDetector(
      onTap: isUploadingImage ? null : onPickImage,
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppTheme.darkGreen.withValues(alpha: 0.12),
          border: Border.all(color: AppTheme.darkGreen, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: isUploadingImage
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.darkGreen,
                ),
              )
            : imageUrl != null && imageUrl.isNotEmpty
            ? Image(
                image: ProfileAvatarCache.providerFor(imageUrl),
                width: 92,
                height: 92,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) =>
                    const Center(child: BrandLogo(size: 52)),
              )
            : const Center(child: BrandLogo(size: 52)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.isLoggedIn) {
      return const _SignInHint(
        message: 'Sign in to edit your name, username, and profile photo.',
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
        avatar: _avatar(profile!['image_url'] as String?),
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
