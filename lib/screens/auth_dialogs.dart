import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../services/auth_models.dart';
import '../theme/app_theme.dart';

class DeleteDialogResult {
  final bool confirmed;
  final String? password;

  const DeleteDialogResult({
    required this.confirmed,
    this.password,
  });
}

String _authErrorMessage(AuthActionResult result, AppStrings s) {
  switch (result.status) {
    case AuthActionStatus.invalidEmail:
      return s.t('Введите корректный Email.', 'Enter a valid email address.');
    case AuthActionStatus.weakPassword:
      return s.t(
        'Пароль должен содержать минимум 6 символов.',
        'Password must be at least 6 characters.',
      );
    case AuthActionStatus.invalidCredentials:
      return s.t('Неверный Email или пароль.', 'Incorrect email or password.');
    case AuthActionStatus.accountConflict:
      return s.t(
        'Этот Email уже привязан к другому аккаунту.',
        'This email is already linked to another account.',
      );
    case AuthActionStatus.offline:
      return s.t(
        'Нет подключения к интернету. Попробуйте позже.',
        'No internet connection. Please try again later.',
      );
    case AuthActionStatus.unsupported:
      return s.t(
        'Этот способ входа недоступен в текущей сборке.',
        'This sign-in method is unavailable in this build.',
      );
    case AuthActionStatus.cancelled:
      return s.t('Операция отменена.', 'Operation cancelled.');
    case AuthActionStatus.failed:
      return s.t(
        'Не удалось выполнить операцию. Попробуйте ещё раз.',
        'Operation failed. Please try again.',
      );
    case AuthActionStatus.success:
      return '';
  }
}

/// Explicit confirmation dialog shown before switching from a Guest Profile
/// (or another session) to an existing account. Never auto-merges progress.
Future<bool> showAccountConflictDialog(
  BuildContext context, {
  required String targetAccountLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final s = AppStrings.of(dialogCtx);
      final c = dialogCtx.appColors;
      return AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          s.t('Аккаунт уже существует', 'Account already exists'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Аккаунт $targetAccountLabel уже зарегистрирован. Автоматическое объединение прогресса отключено, чтобы защитить данные.\n\nПри переключении локальный прогресс текущего профиля сохранится в резервной копии на этом устройстве, а затем загрузятся данные выбранного аккаунта.',
            'Account $targetAccountLabel is already registered. Automatic progress merge is disabled to protect your data.\n\nIf you switch, your current local profile will be saved to a local backup on this device, and the selected account data will be loaded.',
          ),
          style: TextStyle(color: c.textSecondary, height: 1.4, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(s.t('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.primary),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(s.t('Переключиться', 'Switch account')),
          ),
        ],
      );
    },
  );
  return result == true;
}

/// Dialog for linking Email/Password to the current Guest Profile (all Store Flavors).
/// If the email already exists, asks explicit confirmation before switching owners.
Future<AuthActionResult?> showLinkEmailDialog(
  BuildContext context, {
  required Future<AuthActionResult> Function(String email, String password)
      onLink,
  required Future<AuthActionResult> Function(String email, String password)
      onConfirmSwitch,
}) {
  return showDialog<AuthActionResult>(
    context: context,
    builder: (_) => _LinkEmailDialog(
      onLink: onLink,
      onConfirmSwitch: onConfirmSwitch,
    ),
  );
}

class _LinkEmailDialog extends StatefulWidget {
  final Future<AuthActionResult> Function(String email, String password) onLink;
  final Future<AuthActionResult> Function(String email, String password)
      onConfirmSwitch;

  const _LinkEmailDialog({
    required this.onLink,
    required this.onConfirmSwitch,
  });

  @override
  State<_LinkEmailDialog> createState() => _LinkEmailDialogState();
}

class _LinkEmailDialogState extends State<_LinkEmailDialog> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _openLegal(Uri url) async {
    final s = AppStrings.of(context);
    try {
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('Не удалось открыть ссылку', 'Could not open link'),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось открыть ссылку', 'Could not open link'),
          ),
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _error = s.t('Заполните Email и пароль.', 'Enter email and password.');
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final result = await widget.onLink(email, password);
    if (!mounted) return;

    if (result.isSuccess) {
      Navigator.pop(context, result);
      return;
    }

    if (result.status == AuthActionStatus.accountConflict) {
      setState(() => _busy = false);
      final confirmed = await showAccountConflictDialog(
        context,
        targetAccountLabel: email,
      );
      if (!mounted || !confirmed) return;
      setState(() => _busy = true);
      final switchResult = await widget.onConfirmSwitch(email, password);
      if (!mounted) return;
      if (switchResult.isSuccess) {
        Navigator.pop(context, switchResult);
        return;
      }
      setState(() {
        _busy = false;
        _error = _authErrorMessage(switchResult, s);
      });
      return;
    }

    setState(() {
      _busy = false;
      _error = _authErrorMessage(result, s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Привязать Email', 'Link Email'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'Ваш прогресс, кристаллы и место в лиге сохранятся с тем же ID.',
                'Your progress, crystals, and league rank stay under the same ID.',
              ),
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              enabled: !_busy,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: 'Email',
                hintText: 'name@example.com',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passwordCtrl,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              enabled: !_busy,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: s.t('Пароль (от 6 символов)', 'Password (6+ chars)'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: c.danger, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _openLegal(
                    LegalConfig.privacyPolicyUrlForLocale(
                      Localizations.maybeLocaleOf(context),
                    ),
                  ),
                  child: Text(
                    s.t('Политика конфиденциальности', 'Privacy Policy'),
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _openLegal(
                    LegalConfig.termsOfUseUrlForLocale(
                      Localizations.maybeLocaleOf(context),
                    ),
                  ),
                  child: Text(
                    s.t('Условия использования', 'Terms of Use'),
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(s.t('Привязать', 'Link')),
        ),
      ],
    );
  }
}

/// Dialog for signing into an existing Email/Password account.
/// Supports password reset ("Забыли пароль?").
Future<AuthActionResult?> showSignInEmailDialog(
  BuildContext context, {
  required Future<AuthActionResult> Function(String email, String password)
      onSignIn,
  required Future<AuthActionResult> Function(String email) onForgotPassword,
  required bool confirmSwitchFromGuest,
}) {
  return showDialog<AuthActionResult>(
    context: context,
    builder: (_) => _SignInEmailDialog(
      onSignIn: onSignIn,
      onForgotPassword: onForgotPassword,
      confirmSwitchFromGuest: confirmSwitchFromGuest,
    ),
  );
}

class _SignInEmailDialog extends StatefulWidget {
  final Future<AuthActionResult> Function(String email, String password)
      onSignIn;
  final Future<AuthActionResult> Function(String email) onForgotPassword;
  final bool confirmSwitchFromGuest;

  const _SignInEmailDialog({
    required this.onSignIn,
    required this.onForgotPassword,
    required this.confirmSwitchFromGuest,
  });

  @override
  State<_SignInEmailDialog> createState() => _SignInEmailDialogState();
}

class _SignInEmailDialogState extends State<_SignInEmailDialog> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _forgotPassword() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() {
        _isError = true;
        _message = s.t(
          'Введите Email, чтобы сбросить пароль.',
          'Enter your email to reset password.',
        );
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final res = await widget.onForgotPassword(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _isError = !res.isSuccess;
      _message = res.isSuccess
          ? s.t(
              'Письмо для сброса пароля отправлено.',
              'Password reset email sent.',
            )
          : _authErrorMessage(res, s);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _isError = true;
        _message = s.t('Заполните Email и пароль.', 'Enter email and password.');
      });
      return;
    }

    if (widget.confirmSwitchFromGuest) {
      final confirmed = await showAccountConflictDialog(
        context,
        targetAccountLabel: email,
      );
      if (!mounted || !confirmed) return;
    }

    setState(() {
      _busy = true;
      _message = null;
    });
    final res = await widget.onSignIn(email, password);
    if (!mounted) return;
    if (res.isSuccess) {
      Navigator.pop(context, res);
      return;
    }
    setState(() {
      _busy = false;
      _isError = true;
      _message = _authErrorMessage(res, s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Вход по Email', 'Sign in with Email'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              enabled: !_busy,
              style: TextStyle(color: c.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'name@example.com',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passwordCtrl,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              enabled: !_busy,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: s.t('Пароль', 'Password'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _forgotPassword,
                child: Text(s.t('Забыли пароль?', 'Forgot password?')),
              ),
            ),
            if (_message != null)
              Text(
                _message!,
                style: TextStyle(
                  color: _isError ? c.danger : c.success,
                  fontSize: 12.5,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(s.t('Войти', 'Sign in')),
        ),
      ],
    );
  }
}

/// Safe delete-account confirmation dialog with fresh password re-auth and
/// "Забыли пароль?" link for Email/Password accounts.
Future<DeleteDialogResult?> showDeleteAccountDialog(
  BuildContext context, {
  required AuthUserInfo user,
  Future<AuthActionResult> Function(String email)? onForgotPassword,
}) {
  return showDialog<DeleteDialogResult>(
    context: context,
    builder: (_) => _DeleteAccountDialog(
      user: user,
      onForgotPassword: onForgotPassword,
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  final AuthUserInfo user;
  final Future<AuthActionResult> Function(String email)? onForgotPassword;

  const _DeleteAccountDialog({
    required this.user,
    this.onForgotPassword,
  });

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _passwordCtrl = TextEditingController();
  bool _understood = false;
  bool _sendingReset = false;
  String? _resetFeedback;
  bool _resetIsError = false;

  bool get _needsPassword =>
      widget.user.hasPasswordProvider &&
      (widget.user.email ?? '').isNotEmpty;

  bool get _canConfirm {
    if (!_understood) return false;
    if (_needsPassword && _passwordCtrl.text.trim().isEmpty) return false;
    return true;
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleForgotPassword() async {
    final email = widget.user.email;
    if (email == null || email.isEmpty || widget.onForgotPassword == null) {
      return;
    }
    if (_sendingReset) return;
    final s = AppStrings.of(context);
    setState(() {
      _sendingReset = true;
      _resetFeedback = null;
    });
    final res = await widget.onForgotPassword!(email);
    if (!mounted) return;
    setState(() {
      _sendingReset = false;
      _resetIsError = !res.isSuccess;
      _resetFeedback = res.isSuccess
          ? s.t(
              'Письмо для сброса пароля отправлено на $email.',
              'Password reset email sent to $email.',
            )
          : _authErrorMessage(res, s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Удалить аккаунт?', 'Delete account?'),
        style: TextStyle(color: c.danger, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'Будут безвозвратно удалены:\n• ваш аккаунт FitStreak;\n• весь облачный прогресс и запись в лиге;\n• все локальные данные на этом устройстве.',
                'This permanently deletes:\n• your FitStreak account;\n• all cloud progress and league records;\n• all local data on this device.',
              ),
              style: TextStyle(
                color: c.textSecondary,
                height: 1.4,
                fontSize: 13,
              ),
            ),
            if (_needsPassword) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: s.t(
                    'Подтвердите пароль',
                    'Confirm password',
                  ),
                ),
              ),
              if (widget.onForgotPassword != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _sendingReset ? null : _handleForgotPassword,
                    child: Text(s.t('Забыли пароль?', 'Forgot password?')),
                  ),
                ),
              if (_resetFeedback != null)
                Text(
                  _resetFeedback!,
                  style: TextStyle(
                    color: _resetIsError ? c.danger : c.success,
                    fontSize: 12,
                  ),
                ),
            ],
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _understood,
              onChanged: (v) => setState(() => _understood = v ?? false),
              activeColor: c.danger,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                s.t(
                  'Я понимаю, что данные нельзя восстановить',
                  'I understand data cannot be recovered',
                ),
                style: TextStyle(color: c.textPrimary, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            const DeleteDialogResult(confirmed: false),
          ),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: c.danger),
          onPressed: _canConfirm
              ? () => Navigator.pop(
                    context,
                    DeleteDialogResult(
                      confirmed: true,
                      password: _needsPassword ? _passwordCtrl.text : null,
                    ),
                  )
              : null,
          child: Text(s.t('Удалить навсегда', 'Delete permanently')),
        ),
      ],
    );
  }
}
