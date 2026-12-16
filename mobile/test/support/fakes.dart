import 'dart:async';

import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/token_store.dart';

typedef Handler = FutureOr<Response> Function(Request request);

/// Answers GraphQL operations from a handler, and records what was sent.
class FakeLink extends Link {
  FakeLink(this.handler);

  Handler handler;
  final requests = <Request>[];

  List<String?> get operations =>
      requests.map((r) => r.operation.operationName).toList();

  String? bearerOf(Request request) {
    return request.context.entry<HttpLinkHeaders>()?.headers['Authorization'];
  }

  @override
  Stream<Response> request(Request request, [NextLink? forward]) async* {
    requests.add(request);
    yield await handler(request);
  }
}

Response ok(Map<String, dynamic> data) => Response(data: data, response: {});

Response failure(String code) => Response(
  errors: [
    GraphQLError(message: 'boom', extensions: {'code': code}),
  ],
  response: {},
);

Never unreachable() => throw NetworkException(
  originalException: Exception('offline'),
  uri: Uri.parse('http://localhost/graphql'),
);

Map<String, dynamic> tokensJson(String access, String refresh) => {
  'accessToken': access,
  'refreshToken': refresh,
};

Map<String, dynamic> userJson({String name = 'Ada'}) => {
  'id': '1',
  'name': name,
  'email': 'ada@example.com',
};

Map<String, dynamic> goalJson({num target = 2100}) => {
  'maintenanceCalories': 2400,
  'targetCalories': target,
  'targetProtein': 150,
  'targetCarbs': 220.5,
  'targetFat': 70,
};

/// What me and profile answer together for a signed-in account, so a handler
/// can serve both operations with one reply.
Map<String, dynamic> account({String name = 'Ada', bool onboarded = true}) => {
  'me': userJson(name: name),
  'profile': onboarded ? {'goal': goalJson()} : null,
  'meals': <Object>[],
};

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.tokens]);

  Tokens? tokens;

  @override
  Future<Tokens?> read() async => tokens;

  @override
  Future<void> write(Tokens value) async => tokens = value;

  @override
  Future<void> clear() async => tokens = null;
}

ApiClient apiClient(FakeLink link, MemoryTokenStore store) =>
    ApiClient(link: link, tokens: store);
