import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';

const nameMax = 120;
const passwordMin = 8;
const passwordMax = 128;

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email.';
  if (!_email.hasMatch(email)) return 'Enter a valid email.';
  return null;
}

String? validateName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty) return 'Enter your name.';
  if (name.length > nameMax) return 'Use at most $nameMax characters.';
  return null;
}

/// Login accepts any existing password; only registration enforces limits.
String? validateLoginPassword(String? value) =>
    (value ?? '').isEmpty ? 'Enter your password.' : null;

String? validateNewPassword(String? value) {
  final length = (value ?? '').length;
  if (length < passwordMin || length > passwordMax) {
    return 'Use $passwordMin to $passwordMax characters.';
  }
  return null;
}

String errorText(Object error) {
  final code = error is ApiException ? error.code : null;
  return switch (code) {
    'INVALID_CREDENTIALS' => 'Incorrect email or password.',
    'EMAIL_TAKEN' => 'That email is already registered. Try logging in.',
    'BAD_USER_INPUT' => 'Please check the details you entered.',
    ApiException.network =>
      "Can't reach the server. Check your connection and try again.",
    _ => 'Something went wrong. Please try again.',
  };
}

/// Coral header, mango form and lilac footer, scrolling as one page so the
/// form stays reachable on small screens with the keyboard open.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.children,
    required this.footer,
  });

  final String title;
  final List<Widget> children;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final padding = MediaQuery.paddingOf(context);
    // Sized to the screen, so the title can keep clear of the slice.
    final k = (width * 0.19).clamp(48.0, 74.0) / 74;
    final top = padding.top + 20;
    return JuicePage(
      background: coral,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned(
                top: top - 6 * k,
                right: 68 * k - 74 * k,
                child: CitrusSlice(radius: 74 * k),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  24 + padding.left,
                  top,
                  142 * k + 8,
                  24,
                ),
                // The title is already display-sized, and a larger one would
                // not fit beside the slice.
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'NutriLens',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: width < 360 ? 34 : 46,
                          height: 1.02,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          WaveEdge(
            color: mango,
            behind: coral,
            child: Gutter(
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 24),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottom: WaveEdge(
        color: lilac,
        behind: mango,
        child: Gutter(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(top: 8, bottom: 16 + padding.bottom),
              child: footer,
            ),
          ),
        ),
      ),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.validator,
    required this.autofillHint,
    required this.onSubmitted,
    this.enabled = true,
  });

  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final String autofillHint;
  final VoidCallback onSubmitted;
  final bool enabled;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _hidden,
      // Keeps the keyboard from learning the password while it is visible.
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: [widget.autofillHint],
      textInputAction: TextInputAction.done,
      validator: widget.validator,
      onFieldSubmitted: (_) => widget.onSubmitted(),
      decoration: InputDecoration(
        labelText: 'Password',
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(label),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.error,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
