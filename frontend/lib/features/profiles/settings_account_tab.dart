import 'package:flutter/material.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/profile_avatar_cache.dart';
import '../../widgets/brand_logo.dart';

/// Account settings: avatar, username, name, email, location, bio.
class SettingsAccountTab extends StatelessWidget {
  const SettingsAccountTab({
    super.key,
    required this.profile,
    required this.usernameController,
    required this.fullNameController,
    required this.emailController,
    required this.locationController,
    required this.bioController,
    required this.isUploadingImage,
    required this.onPickImage,
  });

  final Map<String, dynamic>? profile;
  final TextEditingController usernameController;
  final TextEditingController fullNameController;
  final TextEditingController emailController;
  final TextEditingController locationController;
  final TextEditingController bioController;
  final bool isUploadingImage;
  final VoidCallback onPickImage;

  InputDecoration _decoration(
    BuildContext context, {
    required String labelText,
    String? hintText,
    Widget? prefixIcon,
    bool alignLabelWithHint = false,
  }) {
    final outlineColor = Theme.of(context).brightness == Brightness.light
        ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
        : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);

    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      isDense: true,
      alignLabelWithHint: alignLabelWithHint,
      prefixIcon: prefixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppTheme.darkGreen, width: 2),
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

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final imageUrl = profile!['image_url'] as String?;
    final keyboard = MediaQuery.of(context).viewInsets.bottom;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(16, 24, 16, 24 + keyboard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Profile',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'How you appear to other riders',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: isUploadingImage ? null : onPickImage,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.darkGreen.withValues(alpha: 0.12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: isUploadingImage
                        ? const Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.darkGreen,
                            ),
                          )
                        : imageUrl != null && imageUrl.isNotEmpty
                        ? Image(
                            image: ProfileAvatarCache.providerFor(imageUrl),
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => const Center(
                              child: BrandLogo(size: 40),
                            ),
                          )
                        : const Center(child: BrandLogo(size: 40)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: usernameController,
              decoration: _decoration(
                context,
                labelText: 'Username',
                hintText: 'Enter username',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Username is required';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: fullNameController,
              decoration: _decoration(
                context,
                labelText: 'Full name',
                hintText: 'Enter your full name',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: emailController,
              decoration: _decoration(
                context,
                labelText: 'Email',
                hintText: 'Enter your email',
              ),
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Email is required';
                }
                if (!value.contains('@')) {
                  return 'Please enter a valid email';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: locationController,
              decoration: _decoration(
                context,
                labelText: 'Location',
                hintText: 'Enter your location',
                prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: bioController,
              decoration: _decoration(
                context,
                labelText: 'Bio',
                hintText: 'Tell us about yourself',
                alignLabelWithHint: true,
              ),
              maxLines: 5,
              minLines: 3,
              keyboardType: TextInputType.multiline,
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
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
