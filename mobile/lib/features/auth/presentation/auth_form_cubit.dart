import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/presentation/auth_form.dart';

class AuthFormState {
  const AuthFormState({this.busy = false, this.error});

  final bool busy;
  final String? error;
}

class AuthFormCubit extends Cubit<AuthFormState> {
  AuthFormCubit(this._repository) : super(const AuthFormState());

  final AuthRepository _repository;

  Future<bool> login(String email, String password) =>
      _submit(() => _repository.login(email, password));

  Future<bool> register(String name, String email, String password) =>
      _submit(() => _repository.register(name, email, password));

  /// Returns whether the request succeeded; a submit while busy is ignored.
  Future<bool> _submit(Future<void> Function() request) async {
    if (state.busy) return false;
    emit(const AuthFormState(busy: true));
    try {
      await request();
      // On success the gate replaces the screen, which closes this cubit.
      if (!isClosed) emit(const AuthFormState());
      return true;
    } catch (e) {
      if (!isClosed) emit(AuthFormState(error: errorText(e)));
      return false;
    }
  }
}
