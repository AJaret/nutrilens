import 'package:flutter/foundation.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/token_store.dart';

enum SessionStatus { loading, signedOut, signedIn, offline }

class AuthUser {
  const AuthUser({required this.name, required this.email});

  final String name;
  final String email;
}

const _userFields = 'id name email';

const _meDocument = 'query Me { me { $_userFields } }';

const _loginDocument =
    '''
mutation Login(\$input: LoginInput!) {
  login(input: \$input) { user { $_userFields } tokens { accessToken refreshToken } }
}
''';

const _registerDocument =
    '''
mutation Register(\$input: RegisterInput!) {
  register(input: \$input) { user { $_userFields } tokens { accessToken refreshToken } }
}
''';

class Session extends ChangeNotifier {
  Session({required ApiClient api, required this._tokens}) : _api = api {
    api.onSessionExpired = _signedOut;
  }

  final ApiClient _api;
  final TokenStore _tokens;

  SessionStatus status = SessionStatus.loading;
  AuthUser? user;

  /// Resumes a stored session. Offline means tokens exist but the server could
  /// not confirm them, so they are kept for a retry.
  Future<void> restore() async {
    _set(SessionStatus.loading);
    if (await _tokens.read() == null) return _signedOut();
    try {
      final data = await _api.send(_meDocument, authenticated: true);
      user = _parseUser(data['me']);
      _set(SessionStatus.signedIn);
    } on ApiException catch (e) {
      if (e.code == 'UNAUTHENTICATED') return _signedOut();
      _set(SessionStatus.offline);
    }
  }

  Future<void> login(String email, String password) => _authenticate(
    _loginDocument,
    'login',
    {'email': email, 'password': password},
  );

  Future<void> register(String name, String email, String password) =>
      _authenticate(_registerDocument, 'register', {
        'name': name,
        'email': email,
        'password': password,
      });

  Future<void> logout() async {
    await _tokens.clear();
    _signedOut();
  }

  Future<void> _authenticate(
    String document,
    String field,
    Map<String, dynamic> input,
  ) async {
    final data = await _api.send(document, variables: {'input': input});
    final payload = data[field] as Map<String, dynamic>;
    final pair = payload['tokens'] as Map<String, dynamic>;
    await _tokens.write(
      Tokens(
        access: pair['accessToken'] as String,
        refresh: pair['refreshToken'] as String,
      ),
    );
    user = _parseUser(payload['user']);
    _set(SessionStatus.signedIn);
  }

  AuthUser _parseUser(Object? json) {
    final map = json as Map<String, dynamic>;
    return AuthUser(name: map['name'] as String, email: map['email'] as String);
  }

  void _signedOut() {
    user = null;
    _set(SessionStatus.signedOut);
  }

  void _set(SessionStatus value) {
    status = value;
    notifyListeners();
  }
}
