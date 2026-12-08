import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lfd_account/lfd_account.dart' hide accountErrorMessage;

import '../../core/themes/app_theme.dart';
import '../../shared/services/account_service.dart';
import '../../shared/services/api_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/profile_avatar_cache.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:lfd_ui/lfd_ui.dart';
import '../../shared/widgets/app_banner.dart';
import '../map/map_settings_store.dart';
import 'settings_app_tab.dart';
import 'settings_profile_tab.dart';
import 'settings_integrations_tab.dart';

/// Tabbed settings sheet: App, Profile, Account (shared/account/SPEC.md),
/// then Integrations.
class ProfileSettingsSheet extends StatefulWidget {
  const ProfileSettingsSheet({
    super.key,
    required this.settings,
    this.profile,
    this.onProfileUpdated,
    this.scrollController,
  });

  final AppSettings settings;
  final Map<String, dynamic>? profile;
  final ValueChanged<Map<String, dynamic>>? onProfileUpdated;
  final ScrollController? scrollController;

  static Future<void> show(
    BuildContext context, {
    required AppSettings settings,
    Map<String, dynamic>? profile,
    ValueChanged<Map<String, dynamic>>? onProfileUpdated,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (context) => DraggableSheetWrapper(
        childBuilder: (scrollController) => ProfileSettingsSheet(
          settings: settings,
          profile: profile,
          onProfileUpdated: onProfileUpdated,
          scrollController: scrollController,
        ),
      ),
    );
  }

  @override
  State<ProfileSettingsSheet> createState() => _ProfileSettingsSheetState();
}

class _ProfileSettingsSheetState extends State<ProfileSettingsSheet>
    with TickerProviderStateMixin {
  final _api = ApiService();
  final _imagePicker = ImagePicker();
  TabController? _tabController;
  int _selectedTabIndex = 0;

  late final TextEditingController _usernameController;
  late final TextEditingController _fullNameController;
  late final TextEditingController _locationController;
  late final TextEditingController _bioController;

  Map<String, dynamic>? _profile;
  bool _isSaving = false;
  bool _isUploadingImage = false;
  String? _saveError;
  String? _usernameError;

  @override
  void initState() {
    super.initState();
    _profile = widget.profile == null
        ? null
        : Map<String, dynamic>.from(widget.profile!);
    _tabController = TabController(length: 4, vsync: this);
    _tabController!.addListener(() {
      if (_tabController!.indexIsChanging) return;
      setState(() => _selectedTabIndex = _tabController!.index);
    });
    _usernameController = TextEditingController(
      text: _profile?['user'] as String? ?? '',
    );
    _fullNameController = TextEditingController(
      text: _profile?['full_name'] as String? ?? '',
    );
    _locationController = TextEditingController(
      text: _profile?['location'] as String? ?? '',
    );
    _bioController = TextEditingController(
      text: _profile?['bio'] as String? ?? '',
    );
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _tabController = null;
    _usernameController.dispose();
    _fullNameController.dispose();
    _locationController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _saveAccount() async {
    if (!AuthService.isLoggedIn || AuthService.userId == null) return;
    if (_usernameController.text.trim().isEmpty) {
      setState(() => _usernameError = 'Username is required');
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final updated = await _api.updateProfile(
        profileId: AuthService.userId!,
        user: _usernameController.text.trim(),
        fullName: _fullNameController.text.trim(),
        location: _locationController.text.trim(),
        bio: _bioController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _isSaving = false;
      });
      AppBanner.show(context, 'Profile updated successfully!');
      widget.onProfileUpdated?.call(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = e.toString();
      });
    }
  }

  Future<void> _pickProfileImage() async {
    if (!AuthService.isLoggedIn ||
        AuthService.userId == null ||
        _isUploadingImage) {
      return;
    }
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
      );
      if (image == null) return;
      if (!mounted) return;
      setState(() => _isUploadingImage = true);
      final url = await _api.uploadImage(File(image.path));
      final updated = await _api.updateProfile(
        profileId: AuthService.userId!,
        imageUrl: url,
      );
      if (!mounted) return;
      ProfileAvatarCache.retain(url);
      setState(() {
        _profile = updated;
        _isUploadingImage = false;
      });
      widget.onProfileUpdated?.call(updated);
      AppBanner.show(context, 'Profile photo updated');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingImage = false);
      AppBanner.show(context, 'Failed to upload photo: $e');
    }
  }

  /// The shared Account tab (shared/account/SPEC.md); Firebase sign-in only
  /// runs in the iOS and Android app.
  Widget _accountTab(BuildContext context) {
    if (!AccountService.available) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Account settings are available in the iOS and Android app.',
        ),
      );
    }
    final media = MediaQuery.of(context);
    return AccountTab(
      account: AccountService.controller,
      deleteDataBody:
          'This deletes your rides, ride photos, stories, routes, guides and '
          'messages. Your account, profile and connected apps stay.',
      errorMessage: accountErrorMessage,
      onDataDeleted: () {
        RideMapRefresh.notify();
        StoryCatalogRefresh.notify(dropMap: true);
      },
      onAccountDeleted: () {
        if (mounted) Navigator.of(context).pop();
      },
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        32 + media.viewInsets.bottom + media.padding.bottom,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.settings,
        MapSettingsStore.instance,
      ]),
      builder: (context, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final controller = _tabController;
            if (controller == null) return const SizedBox.shrink();
            final height = widget.scrollController != null
                ? constraints.maxHeight
                : MediaQuery.of(context).size.height * 0.9;
            final scheme = Theme.of(context).colorScheme;
            return Container(
              height: height,
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                    child: Row(
                      children: [
                        Text(
                          'Settings',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  TabBar(
                    controller: controller,
                    labelColor: AppTheme.darkGreen,
                    unselectedLabelColor: scheme.onSurface.withValues(
                      alpha: 0.6,
                    ),
                    indicatorColor: AppTheme.darkGreen,
                    tabs: const [
                      Tab(text: 'App'),
                      Tab(text: 'Profile'),
                      Tab(text: 'Account'),
                      Tab(text: 'Integrations'),
                    ],
                  ),
                  Flexible(
                    child: TabBarView(
                      controller: controller,
                      children: [
                        SettingsAppTab(
                          settings: widget.settings,
                          showPlaceLabels:
                              MapSettingsStore.instance.showPlaceLabels,
                          onShowPlaceLabelsChanged:
                              MapSettingsStore.instance.setShowPlaceLabels,
                          scrollController: widget.scrollController,
                        ),
                        SettingsProfileTab(
                          profile: _profile,
                          usernameController: _usernameController,
                          fullNameController: _fullNameController,
                          locationController: _locationController,
                          bioController: _bioController,
                          isUploadingImage: _isUploadingImage,
                          onPickImage: _pickProfileImage,
                          usernameError: _usernameError,
                          onUsernameChanged: (_) {
                            if (_usernameError != null) {
                              setState(() => _usernameError = null);
                            }
                          },
                        ),
                        _accountTab(context),
                        const SettingsIntegrationsTab(),
                      ],
                    ),
                  ),
                  if (_selectedTabIndex == 1 && AuthService.isLoggedIn)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_saveError != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                _saveError!,
                                style: TextStyle(color: scheme.error),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _isSaving
                                      ? null
                                      : () => Navigator.of(context).pop(),
                                  child: const Text('Cancel'),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _isSaving ? null : _saveAccount,
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('Save'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// Settings | Logout row matching Mesozoica’s profile header actions.
class ProfileActionRow extends StatelessWidget {
  const ProfileActionRow({super.key, required this.onSettings, this.onLogout});

  final VoidCallback onSettings;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.darkGreen;
    final textStyle = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w500);

    Widget button({
      required IconData icon,
      required String label,
      required VoidCallback onPressed,
    }) {
      return Expanded(
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18, color: color),
          label: Text(label, style: textStyle),
          style: TextButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(vertical: 14),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      child: Row(
        children: [
          button(
            icon: Icons.settings_outlined,
            label: 'Settings',
            onPressed: onSettings,
          ),
          if (onLogout != null)
            button(icon: Icons.logout, label: 'Logout', onPressed: onLogout!),
        ],
      ),
    );
  }
}
