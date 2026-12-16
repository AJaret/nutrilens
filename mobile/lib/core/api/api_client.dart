import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:nutrilens/core/api/token_store.dart';

class ApiException implements Exception {
  const ApiException(this.code);

  /// Used when the server could not be reached or answered with a non-GraphQL
  /// payload.
  static const network = 'NETWORK';

  final String code;

  @override
  String toString() => 'ApiException($code)';
}

const _refreshDocument = '''
mutation RefreshToken(\$token: String!) {
  refreshToken(refreshToken: \$token) { accessToken refreshToken }
}
''';

final _operationName = RegExp(r'^\s*(?:query|mutation)\s+(\w+)');

class ApiClient {
  ApiClient({required Link link, required this._tokens})
    : _client = GraphQLClient(
        link: link,
        cache: GraphQLCache(),
        defaultPolicies: DefaultPolicies(
          query: Policies(
            fetch: FetchPolicy.noCache,
            error: ErrorPolicy.none,
            cacheReread: CacheRereadPolicy.ignoreAll,
          ),
        ),
      );

  final GraphQLClient _client;
  final TokenStore _tokens;
  Future<Tokens>? _refreshing;

  /// Called when the stored session can no longer be used (refresh rejected).
  void Function()? onSessionExpired;

  /// Runs one operation and returns its data. With [authenticated], adds the
  /// bearer token and, on UNAUTHENTICATED, refreshes once and retries once.
  Future<Map<String, dynamic>> send(
    String document, {
    Map<String, dynamic> variables = const {},
    bool authenticated = false,
  }) async {
    if (!authenticated) return _post(document, variables);

    final tokens = await _tokens.read();
    if (tokens == null) throw const ApiException('UNAUTHENTICATED');
    try {
      return await _post(document, variables, access: tokens.access);
    } on ApiException catch (e) {
      if (e.code != 'UNAUTHENTICATED') rethrow;
    }

    final fresh = await _refresh(tokens.access);
    try {
      return await _post(document, variables, access: fresh.access);
    } on ApiException catch (e) {
      if (e.code == 'UNAUTHENTICATED') await _expire();
      rethrow;
    }
  }

  // All concurrent callers wait on the same request, so a rotated refresh
  // token is never spent twice.
  Future<Tokens> _refresh(String staleAccess) {
    return _refreshing ??= _doRefresh(staleAccess)
        .whenComplete(() => _refreshing = null);
  }

  Future<Tokens> _doRefresh(String staleAccess) async {
    final current = await _tokens.read();
    if (current == null) throw const ApiException('UNAUTHENTICATED');
    // Another request already rotated the tokens after this one read them.
    if (current.access != staleAccess) return current;
    final Map<String, dynamic> data;
    try {
      data = await _post(_refreshDocument, {'token': current.refresh});
    } on ApiException catch (e) {
      if (e.code == 'UNAUTHENTICATED') await _expire();
      rethrow;
    }
    // The user may have logged out, or in again, while this was in flight.
    if (await _tokens.read() != current) {
      throw const ApiException('UNAUTHENTICATED');
    }
    final json = data['refreshToken'] as Map<String, dynamic>;
    final fresh = Tokens(
      access: json['accessToken'] as String,
      refresh: json['refreshToken'] as String,
    );
    await _tokens.write(fresh);
    return fresh;
  }

  Future<void> _expire() async {
    await _tokens.clear();
    onSessionExpired?.call();
  }

  Future<Map<String, dynamic>> _post(
    String document,
    Map<String, dynamic> variables, {
    String? access,
  }) async {
    // Queries and mutations are both POSTed by HttpLink, so one entry point.
    final result = await _client.query(
      QueryOptions(
        document: gql(document),
        operationName: _operationName.firstMatch(document)?.group(1),
        variables: variables,
        fetchPolicy: FetchPolicy.noCache,
        context: access == null
            ? const Context()
            : Context.fromList([
                HttpLinkHeaders(headers: {'Authorization': 'Bearer $access'}),
              ]),
      ),
    );
    final error = result.exception;
    if (error == null) return result.data ?? const {};
    if (error.graphqlErrors.isNotEmpty) {
      final code = error.graphqlErrors.first.extensions?['code'];
      throw ApiException(code is String ? code : 'INTERNAL_SERVER_ERROR');
    }
    throw const ApiException(ApiException.network);
  }
}
