import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';

import '../../core/themes/app_theme.dart';
import '../../shared/services/account_service.dart';
import '../../shared/services/auth_service.dart';

/// Account tab from learnfromdata shared/account/SPEC.md: email, password,
/// sign-in methods, and deleting data or the account.
class SettingsAccountTab extends StatefulWidget {
  const SettingsAccountTab({super.key, this.onAccountDeleted});

  /// Called after the account is gone and the rider is signed out.
  final VoidCallback? onAccountDeleted;

  @override
  State<SettingsAccountTab> createState() => _SettingsAccountTabState();
}

class _SettingsAccountTabState extends State<SettingsAccountTab> {
  final _email = TextEditingController();
  final _emailPassword = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _passwordKey = GlobalKey();
  String? _running;
  String? _error;
  String? _notice;

  AccountController get _account => AccountService.controller;

  @override
  void initState() {
    super.initState();
    if (AccountService.available) _email.text = _account.email ?? '';
  }

  @override
  void dispose() {
    for (final c in [
      _email,
      _emailPassword,
      _currentPassword,
      _newPassword,
      _confirmPassword,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Runs one action at a time; [key] names it for its spinner.
  Future<void> _run(String key, Future<String?> Function() action) async {
    setState(() {
      _running = key;
      _error = null;
      _notice = null;
    });
    try {
      final notice = await action();
      if (mounted) setState(() => _notice = notice);
    } catch (error) {
      if (mounted) setState(() => _error = accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _running = null);
    }
  }

  void _changeEmail() => _run('email', () async {
    final next = _email.text.trim();
    if (next.isEmpty || next == _account.email) return null;
    final sent = await _account.changeEmail(
      next,
      currentPassword: _emailPassword.text,
    );
    _emailPassword.clear();
    return sent
        ? 'We sent a confirmation link to $next. Your email changes once you open it.'
        : null;
  });

  void _setPassword() => _run('password', () async {
    if (_newPassword.text != _confirmPassword.text) {
      throw const AccountException(
        AccountError.weakPassword,
        'The new passwords do not match.',
      );
    }
    final adding = !_account.hasPassword;
    final done = await _account.setPassword(
      currentPassword: _currentPassword.text,
      newPassword: _newPassword.text,
    );
    if (!done) return null;
    _currentPassword.clear();
    _newPassword.clear();
    _confirmPassword.clear();
    return adding
        ? 'Password added. You can now sign in with your email.'
        : 'Password changed.';
  });

  void _link(SignInMethod method) {
    if (method == SignInMethod.password) {
      final target = _passwordKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 300),
        );
      }
      return;
    }
    _run(method.name, () async {
      final linked = await _account.link(method);
      return linked ? '${method.label} linked.' : null;
    });
  }

  Future<void> _unlink(SignInMethod method) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Unlink ${method.label}?'),
        content: Text(
          'You will no longer be able to sign in with ${method.label}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(method.name, () async {
      await _account.unlink(method);
      return '${method.label} unlinked.';
    });
  }

  Future<void> _deleteData() async {
    if (!await _confirmTyped(
      title: 'Delete your data?',
      body:
          'This deletes your rides, ride photos, stories, routes, guides and '
          'messages. Your account, profile and connected apps stay.',
      phrase: 'DELETE DATA',
    )) {
      return;
    }
    await _run('data', () async {
      await _account.deleteData();
      RideMapRefresh.notify();
      StoryCatalogRefresh.notify(dropMap: true);
      return 'Your data was deleted.';
    });
  }

  Future<void> _deleteAccount() async {
    if (!await _confirmTyped(
      title: 'Delete your account?',
      body:
          'This permanently deletes your account, profile, photo and all your '
          'data. It cannot be undone.',
      phrase: 'DELETE',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _running = 'account';
      _error = null;
    });
    try {
      await _account.deleteAccount();
      widget.onAccountDeleted?.call();
    } catch (error) {
      if (mounted) {
        setState(() {
          _running = null;
          _error = accountErrorMessage(error);
        });
      }
    }
  }

  Future<bool> _confirmTyped({
    required String title,
    required String body,
    required String phrase,
  }) async {
    final typed = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(body),
                const SizedBox(height: 16),
                Text('Type $phrase to confirm.'),
                const SizedBox(height: 8),
                TextField(
                  controller: typed,
                  autofocus: true,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: phrase,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: typed.text.trim() == phrase
                    ? () => Navigator.pop(context, true)
                    : null,
                child: Text(
                  'Delete',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ),
      );
      return ok == true;
    } finally {
      typed.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AccountService.available) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Account settings are available in the iOS and Android app.',
        ),
      );
    }
    return ListenableBuilder(
      listenable: _account,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final account = _account;
    final scheme = Theme.of(context).colorScheme;
    final busy = _running != null;
    final hasPassword = account.hasPassword;
    final finePrint = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );

    Widget heading(String text, {Key? key, Color? color}) => Padding(
      key: key,
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );

    Widget field(
      TextEditingController controller,
      String label, {
      bool secret = false,
      TextInputType? type,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        obscureText: secret,
        keyboardType: type,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: AppTheme.darkGreen, width: 2),
          ),
        ),
      ),
    );

    Widget action(String key, String label, VoidCallback onPressed) => Align(
      alignment: Alignment.centerRight,
      child: FilledButton.tonal(
        onPressed: busy ? null : onPressed,
        child: _running == key
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          ),
        if (_notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(_notice!),
          ),
        heading('Email'),
        field(_email, 'Email', type: TextInputType.emailAddress),
        if (hasPassword)
          field(_emailPassword, 'Current password', secret: true),
        action('email', 'Change email', _changeEmail),
        heading('Password', key: _passwordKey),
        if (!hasPassword)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Add a password to also sign in with your email.',
              style: finePrint,
            ),
          ),
        if (hasPassword)
          field(_currentPassword, 'Current password', secret: true),
        field(_newPassword, 'New password', secret: true),
        field(_confirmPassword, 'Confirm new password', secret: true),
        action(
          'password',
          hasPassword ? 'Change password' : 'Add password',
          _setPassword,
        ),
        heading('Sign-in methods'),
        for (final method in SignInMethod.values.where(
          account.methods.contains,
        ))
          _MethodRow(
            method: method,
            linked: account.linked.contains(method),
            canUnlink: account.canUnlink(method),
            running: _running == method.name,
            enabled: !busy,
            finePrint: finePrint,
            onLink: () => _link(method),
            onUnlink: () => _unlink(method),
          ),
        heading('Danger zone', color: scheme.error),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : _deleteData,
                icon: _running == 'data'
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_sweep_outlined),
                label: const Text('Delete data'),
                style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: busy ? null : _deleteAccount,
                icon: _running == 'account'
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onError,
                        ),
                      )
                    : const Icon(Icons.delete_forever_outlined),
                label: const Text('Delete account'),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
      ],
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({
    required this.method,
    required this.linked,
    required this.canUnlink,
    required this.running,
    required this.enabled,
    required this.finePrint,
    required this.onLink,
    required this.onUnlink,
  });

  final SignInMethod method;
  final bool linked;
  final bool canUnlink;
  final bool running;
  final bool enabled;
  final TextStyle? finePrint;
  final VoidCallback onLink;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final icon = switch (method) {
      SignInMethod.password => Icons.lock_outline,
      SignInMethod.google => Icons.g_mobiledata,
      SignInMethod.apple => Icons.apple,
    };
    final Widget trailing;
    if (running) {
      trailing = const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (!linked) {
      trailing = TextButton(
        onPressed: enabled ? onLink : null,
        child: const Text('Link'),
      );
    } else if (canUnlink) {
      trailing = TextButton(
        onPressed: enabled ? onUnlink : null,
        child: const Text('Unlink'),
      );
    } else {
      trailing = SizedBox(
        width: 140,
        child: Text(
          'Link another method before removing this one.',
          style: finePrint,
          textAlign: TextAlign.end,
        ),
      );
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(method.label),
      subtitle: Text(linked ? 'Linked' : 'Not linked'),
      trailing: trailing,
    );
  }
}
