import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/auth/auth_form.dart';
import 'package:nutrilens/auth/session.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.session,
    required this.onRegister,
  });

  final Session session;
  final VoidCallback onRegister;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await widget.session.login(_email.text.trim(), _password.text);
      TextInput.finishAutofillContext();
    } catch (e) {
      error = errorText(e);
    }
    // On success the gate replaces this screen, so it may already be gone.
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Welcome back',
      children: [
        Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                autocorrect: false,
                validator: validateEmail,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                enabled: !_busy,
                validator: validateLoginPassword,
                autofillHint: AutofillHints.password,
                onSubmitted: _submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (_error != null) ErrorBanner(_error!),
        SubmitButton(label: 'Log in', busy: _busy, onPressed: _submit),
        TextButton(
          onPressed: _busy ? null : widget.onRegister,
          child: const Text('Create an account'),
        ),
      ],
    );
  }
}
