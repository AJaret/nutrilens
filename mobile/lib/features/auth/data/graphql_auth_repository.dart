import 'dart:async';

import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/domain/auth_user.dart';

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

class GraphqlAuthRepository implements AuthRepository {
  GraphqlAuthRepository({required ApiClient api, required this._tokens})
    : _api = api {
    api.onSessionExpired = () => _changes.add(null);
  }

  final ApiClient _api;
  final TokenStore _tokens;
  // Sync, so a listener sees the new user before login() returns.
  final _changes = StreamController<AuthUser?>.broadcast(sync: true);

  @override
  Stream<AuthUser?> get userChanges => _changes.stream;

  @override
  Future<AuthUser?> currentUser() async {
    if (await _tokens.read() == null) return null;
    try {
      final data = await _api.send(_meDocument, authenticated: true);
      return _parseUser(data['me']);
    } on ApiException catch (e) {
      if (e.code == 'UNAUTHENTICATED') return null;
      rethrow;
    }
  }

  @override
  Future<void> login(String email, String password) => _authenticate(
    _loginDocument,
    'login',
    {'email': email, 'password': password},
  );

  @override
  Future<void> register(String name, String email, String password) =>
      _authenticate(_registerDocument, 'register', {
        'name': name,
        'email': email,
        'password': password,
      });

  @override
  Future<void> logout() async {
    await _tokens.clear();
    _changes.add(null);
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
    _changes.add(_parseUser(payload['user']));
  }

  AuthUser _parseUser(Object? json) {
    final map = json as Map<String, dynamic>;
    return AuthUser(name: map['name'] as String, email: map['email'] as String);
  }
}
