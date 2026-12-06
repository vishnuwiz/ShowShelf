import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../auth_service.dart';
import '../theme.dart';
import '../ui/kit.dart';
import 'login.dart';

/// Red for the delete action, readable on both themes.
Color dangerColor(Ss c) => c.isDark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E);

/// Asks for confirmation, then deletes the account through [AccountScope.deleteAccount].
/// Email accounts type their password again, since deleting is the one thing that must be sure.
Future<void> confirmDeleteAccount(BuildContext context) {
  final scope = AccountScope.maybeOf(context);
  if (scope == null || scope.user == null || scope.deleteAccount == null) return Future.value();
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteDialog(user: scope.user!, delete: scope.deleteAccount!),
  );
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.user, required this.delete});
  final AppUser user;
  final Future<void> Function({String? password}) delete;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error, _passwordError;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final needsPassword = widget.user.hasPassword;
    if (needsPassword && _password.text.isEmpty) {
      setState(() => _passwordError = 'Enter your password to confirm.');
      return;
    }
    final nav = Navigator.of(context, rootNavigator: true);
    setState(() {
      _busy = true;
      _error = null;
      _passwordError = null;
    });
    try {
      await widget.delete(password: needsPassword ? _password.text : null);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.cancelled) return;
        if (e.field == AuthField.password) {
          _passwordError = e.message;
        } else {
          _error = e.message;
        }
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete your account. Check your connection and try again.';
      });
      return;
    }
    // The account is gone and the app is back at sign-in. Close this and the screens above it.
    nav.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final red = dangerColor(c);
    final guest = widget.user.isGuest;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        backgroundColor: c.card,
        title: Text('Delete your account?', style: ts(18, w: FontWeight.w700, color: c.text)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                guest
                    ? 'This deletes your guest shelf for good: your watchlist, ratings, watched episodes and reminders. It cannot be undone.'
                    : 'This deletes your shelf, profile, username and reviews for good, and closes your account. It cannot be undone.',
                style: ts(14, color: c.sub, height: 1.4),
              ),
              if (widget.user.hasPassword) ...[
                const SizedBox(height: 16),
                LabeledField(
                  label: 'Password',
                  controller: _password,
                  obscure: true,
                  error: _passwordError,
                  action: TextInputAction.done,
                  onSubmit: _go,
                ),
              ] else if (!guest) ...[
                const SizedBox(height: 12),
                Text('You will be asked to sign in with Google once more to confirm.', style: ts(13, color: c.sub, height: 1.4)),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: ts(13, w: FontWeight.w600, color: red, height: 1.4)),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text('Cancel', style: ts(15, w: FontWeight.w600, color: c.accentInk)),
          ),
          TextButton(
            onPressed: _busy ? null : _go,
            child: Text(_busy ? 'Deleting…' : 'Delete forever', style: ts(15, w: FontWeight.w700, color: red)),
          ),
        ],
      ),
    );
  }
}
