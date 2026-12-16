import 'package:nutrilens/core/api/api_exception.dart';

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
