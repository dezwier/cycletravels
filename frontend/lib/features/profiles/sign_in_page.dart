import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart' hide accountErrorMessage;

import '../../core/themes/app_theme.dart';
import '../../shared/services/account_service.dart';
import '../../shared/services/auth_service.dart';
import '../../shared/services/profile_api_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../widgets/brand_logo.dart';

/// Sign in or create an account: the shared screen (lfd_account `SignInView`,
/// learnfromdata shared/account/SPEC.md), with the Cycle Travels logo.
class SignInPage extends StatelessWidget {
  final VoidCallback? onAuthSuccess;
  final Widget? header;

  const SignInPage({super.key, this.onAuthSuccess, this.header});

  /// The new rider gets a made-up username; set the one they chose.
  static Future<void> _saveUsername(String username) async {
    final id = AuthService.userId;
    if (id == null) return;
    await ProfileApiService().updateProfile(profileId: id, user: username);
  }

  @override
  Widget build(BuildContext context) {
    final logo = Column(
      children: [
        if (header != null) ...[header!, const SizedBox(height: 8)],
        const BrandLogo(size: 72),
      ],
    );
    if (!AccountService.available) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              logo,
              const SizedBox(height: 24),
              const Text('Sign-in works in the iOS and Android app.', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    void say(String message) => AppBanner.show(context, message);
    return Padding(
      padding: EdgeInsets.only(bottom: ShellOverlayPanel.contentBottomInset(context)),
      child: SignInView(
        account: AccountService.controller,
        saveUsername: _saveUsername,
        errorMessage: accountErrorMessage,
        onError: say,
        onNotice: say,
        onSignedIn: onAuthSuccess,
        header: logo,
        footer: kDebugMode ? _testUsers : null,
      ),
    );
  }

  /// Debug builds only: fill in one of the test riders.
  static Widget _testUsers(BuildContext context, SignInViewState view, bool signUp) {
    if (signUp) return const SizedBox.shrink();
    const emails = ['dewaele.desire@gmail.com', 'testuser2@gmail.com', 'testuser3@gmail.com'];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          for (var i = 0; i < emails.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: view.isBusy ? null : () => view.fill(email: emails[i], password: 'password123'),
                icon: const Icon(Icons.person, size: 18),
                label: Text('User ${i + 1}'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.darkGreen,
                  side: const BorderSide(color: AppTheme.darkGreen),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
