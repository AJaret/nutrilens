import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/domain/auth_user.dart';

sealed class SessionState {
  const SessionState();
}

class SessionLoading extends SessionState {
  const SessionLoading();
}

class SessionSignedOut extends SessionState {
  const SessionSignedOut();
}

/// Tokens exist but the server could not confirm them, so they are kept.
class SessionOffline extends SessionState {
  const SessionOffline();
}

class SessionSignedIn extends SessionState {
  const SessionSignedIn(this.user);

  final AuthUser user;
}

class SessionCubit extends Cubit<SessionState> {
  SessionCubit(this._repository) : super(const SessionLoading()) {
    _subscription = _repository.userChanges.listen(
      (user) =>
          emit(user == null ? const SessionSignedOut() : SessionSignedIn(user)),
    );
  }

  final AuthRepository _repository;
  late final StreamSubscription<AuthUser?> _subscription;

  /// Only restore shows the loading state: a login attempt must not, or the
  /// gate would swap the form and lose what the user typed.
  Future<void> restore() async {
    emit(const SessionLoading());
    try {
      final user = await _repository.currentUser();
      emit(user == null ? const SessionSignedOut() : SessionSignedIn(user));
    } on ApiException {
      emit(const SessionOffline());
    }
  }

  Future<void> logout() => _repository.logout();

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
