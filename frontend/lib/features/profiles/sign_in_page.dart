import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart' hide accountErrorMessage;

import '../../core/themes/app_theme.dart';
import '../../shared/services/account_service.dart';
import '../../shared/widgets/app_banner.dart';
import '../../shell/shell_overlay_panel.dart';
import '../../widgets/brand_logo.dart';

/// Sign in or create an account with email, Google or Apple
/// (learnfromdata shared/account/SPEC.md, Sign-in screen).
class SignInPage extends StatefulWidget {
  final VoidCallback? onAuthSuccess;
  final Widget? header;

  const SignInPage({super.key, this.onAuthSuccess, this.header});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  static final _noAccount = ChangeNotifier();
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _creating = false;
  bool _obscurePassword = true;
  bool _appleAvailable = false;

  @override
  void initState() {
    super.initState();
    if (AccountService.available &&
        AccountService.controller.methods.contains(SignInMethod.apple)) {
      AccountService.controller.isAvailable(SignInMethod.apple).then((ok) {
        if (mounted) setState(() => _appleAvailable = ok);
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _fillTestUser(String email) {
    setState(() {
      _emailController.text = email;
      _passwordController.text = 'password123';
    });
  }

  /// Runs one sign-in action; a closed Google or Apple sheet shows nothing.
  Future<void> _run(
    Future<Object?> Function(AccountController account) action,
  ) async {
    if (!AccountService.available) {
      AppBanner.show(context, 'Sign-in works in the iOS and Android app.');
      return;
    }
    try {
      final result = await action(AccountService.controller);
      if (result == false || !mounted) return;
      widget.onAuthSuccess?.call();
    } catch (error) {
      if (mounted) AppBanner.show(context, accountErrorMessage(error));
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    await _run(
      (account) => _creating
          ? account.createAccount(email, password)
          : account.signInWithEmail(email, password),
    );
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      AppBanner.show(context, 'Enter your email first.');
      return;
    }
    if (!AccountService.available) return;
    try {
      await AccountService.controller.sendPasswordReset(email);
    } on AccountException catch (error) {
      // Only a malformed address is worth saying; never reveal who exists.
      if (error.error == AccountError.invalidEmail) {
        if (mounted) AppBanner.show(context, error.message);
        return;
      }
    }
    if (mounted) {
      AppBanner.show(
        context,
        'If an account exists, we sent a link to $email.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = AccountService.available ? AccountService.controller : null;
    return ListenableBuilder(
      listenable: account ?? _noAccount,
      builder: (context, _) => _buildForm(context, account?.busy),
    );
  }

  Widget _buildForm(BuildContext context, SignInMethod? busy) {
    final loading = busy != null;
    final theme = Theme.of(context);

    Widget providerButton(SignInMethod method, Widget icon) =>
        OutlinedButton.icon(
          onPressed: loading
              ? null
              : () => _run((account) => account.signInWith(method)),
          icon: busy == method
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : icon,
          label: Text('Continue with ${method.label}'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            foregroundColor: theme.colorScheme.onSurface,
          ),
        );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        ShellOverlayPanel.contentBottomInset(context),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.header != null) ...[
              widget.header!,
              const SizedBox(height: 16),
            ],
            const BrandLogo(size: 96),
            const SizedBox(height: 32),
            Text(
              _creating ? 'Join Cycle Travels' : 'Welcome Back',
              style: theme.textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _creating
                  ? 'Create your account to start your cycling adventures'
                  : 'Sign in to continue your cycling adventures',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            providerButton(
              SignInMethod.google,
              const Icon(Icons.g_mobiledata, size: 28),
            ),
            if (_appleAvailable) ...[
              const SizedBox(height: 12),
              providerButton(SignInMethod.apple, const Icon(Icons.apple)),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: theme.textTheme.bodySmall),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.email),
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'Please enter your email';
                if (!email.contains('@')) return 'Please enter a valid email';
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'Enter your password',
                prefixIcon: const Icon(Icons.lock),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                border: const OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter your password';
                }
                if (_creating &&
                    value.length < AccountException.minPasswordLength) {
                  return 'Use at least ${AccountException.minPasswordLength} characters';
                }
                return null;
              },
            ),
            if (!_creating)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: loading ? null : _forgotPassword,
                  child: const Text('Forgot password?'),
                ),
              ),
            if (kDebugMode) ...[
              const SizedBox(height: 12),
              _TestUsers(enabled: !loading, onPick: _fillTestUser),
            ],
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: loading ? null : _submit,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: busy == SignInMethod.password
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _creating ? 'Create account' : 'Sign In',
                      style: const TextStyle(fontSize: 16),
                    ),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: loading
                  ? null
                  : () => setState(() => _creating = !_creating),
              child: RichText(
                text: TextSpan(
                  style: theme.textTheme.bodyMedium,
                  children: [
                    TextSpan(
                      text: _creating
                          ? 'Already have an account? '
                          : "Don't have an account? ",
                    ),
                    TextSpan(
                      text: _creating ? 'Sign in' : 'Register',
                      style: const TextStyle(
                        color: AppTheme.darkGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Debug builds only: fill in one of the test riders.
class _TestUsers extends StatelessWidget {
  const _TestUsers({required this.enabled, required this.onPick});

  final bool enabled;
  final ValueChanged<String> onPick;

  static const _emails = [
    'dewaele.desire@gmail.com',
    'testuser2@gmail.com',
    'testuser3@gmail.com',
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _emails.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: enabled ? () => onPick(_emails[i]) : null,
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
    );
  }
}
