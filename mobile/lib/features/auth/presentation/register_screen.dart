import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/widgets.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/presentation/auth_form.dart';
import 'package:nutrilens/features/auth/presentation/auth_form_cubit.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.onLogin});

  final VoidCallback onLogin;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final _cubit = AuthFormCubit(context.read<AuthRepository>());

  @override
  void dispose() {
    _cubit.close();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final done = await _cubit.register(
      _name.text.trim(),
      _email.text.trim(),
      _password.text,
    );
    if (done) TextInput.finishAutofillContext();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthFormCubit, AuthFormState>(
      bloc: _cubit,
      builder: (context, form) => _build(form),
    );
  }

  Widget _build(AuthFormState form) {
    return AuthPage(
      title: 'Create your account',
      footer: TextButton(
        onPressed: form.busy ? null : widget.onLogin,
        child: const Text('I already have an account'),
      ),
      children: [
        Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                enabled: !form.busy,
                keyboardType: TextInputType.name,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: validateName,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                enabled: !form.busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                validator: validateEmail,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 16),
              PasswordField(
                controller: _password,
                enabled: !form.busy,
                validator: validateNewPassword,
                autofillHint: AutofillHints.newPassword,
                onSubmitted: _submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (form.error case final error?) ErrorBanner(error),
        SubmitButton(
          label: 'Create account',
          busy: form.busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}
