import 'package:nutrilens/features/auth/domain/auth_user.dart';

abstract interface class AuthRepository {
  /// Emits the user on login or register, and null on logout or when the
  /// session expires.
  Stream<AuthUser?> get userChanges;

  /// Null when there is no usable session. Other failures throw an
  /// `ApiException` and keep the stored tokens, so the caller can retry.
  Future<AuthUser?> currentUser();

  Future<void> login(String email, String password);

  Future<void> register(String name, String email, String password);

  Future<void> logout();
}
