import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/api/token_store.dart';

import '../../support/fakes.dart';

const _doc = 'query Ping { me { id } }';

void main() {
  late MemoryTokenStore store;
  late int expired;

  setUp(() {
    store = MemoryTokenStore(const Tokens(access: 'a1', refresh: 'r1'));
    expired = 0;
  });

  ApiClient build(FakeLink link) =>
      apiClient(link, store)..onSessionExpired = () => expired++;

  Future<ApiException> failureOf(Future<void> call) async {
    try {
      await call;
    } on ApiException catch (e) {
      return e;
    }
    fail('expected an ApiException');
  }

  test('sends the access token as a bearer header', () async {
    final link = FakeLink((_) => ok({'me': userJson()}));
    final data = await build(link).send(_doc, authenticated: true);

    expect(data['me'], userJson());
    expect(link.bearerOf(link.requests.single), 'Bearer a1');
  });

  test('does not send a bearer header on public operations', () async {
    final link = FakeLink((_) => ok({'x': 1}));
    await build(link).send('mutation Login { x }');

    expect(link.bearerOf(link.requests.single), isNull);
  });

  test('refreshes once on UNAUTHENTICATED, stores and retries', () async {
    late final FakeLink link;
    link = FakeLink((r) {
      switch (r.operation.operationName) {
        case 'Ping':
          return link.bearerOf(r) == 'Bearer a2'
              ? ok({'me': userJson()})
              : failure('UNAUTHENTICATED');
        default:
          return ok({'refreshToken': tokensJson('a2', 'r2')});
      }
    });
    final data = await build(link).send(_doc, authenticated: true);
    expect(data['me'], userJson());
    expect(link.operations, ['Ping', 'RefreshToken', 'Ping']);
    expect(store.tokens, const Tokens(access: 'a2', refresh: 'r2'));
    expect(expired, 0);
  });

  test('concurrent requests share one refresh', () async {
    late final FakeLink link;
    link = FakeLink((r) {
      if (r.operation.operationName == 'RefreshToken') {
        return ok({'refreshToken': tokensJson('a2', 'r2')});
      }
      return link.bearerOf(r) == 'Bearer a2'
          ? ok({'me': userJson()})
          : failure('UNAUTHENTICATED');
    });
    final api = build(link);
    await Future.wait([
      api.send(_doc, authenticated: true),
      api.send(_doc, authenticated: true),
      api.send(_doc, authenticated: true),
    ]);

    expect(link.operations.where((o) => o == 'RefreshToken'), hasLength(1));
  });

  test('a stale-token failure retries with the newer stored token', () async {
    late final FakeLink link;
    link = FakeLink((r) {
      if (link.requests.length == 1) {
        // Another request finished a refresh while this one was in flight.
        store.tokens = const Tokens(access: 'a2', refresh: 'r2');
        return failure('UNAUTHENTICATED');
      }
      return ok({'me': userJson()});
    });
    await build(link).send(_doc, authenticated: true);

    expect(link.operations, ['Ping', 'Ping']);
    expect(link.bearerOf(link.requests.last), 'Bearer a2');
  });

  test('rejected refresh clears tokens and signals expiry once', () async {
    final link = FakeLink((r) => failure('UNAUTHENTICATED'));
    final api = build(link);
    final error = await failureOf(api.send(_doc, authenticated: true));

    expect(error.code, 'UNAUTHENTICATED');
    expect(store.tokens, isNull);
    expect(expired, 1);
    expect(link.operations, ['Ping', 'RefreshToken']);
  });

  test('still UNAUTHENTICATED after a good refresh ends the session', () async {
    final link = FakeLink((r) {
      return r.operation.operationName == 'RefreshToken'
          ? ok({'refreshToken': tokensJson('a2', 'r2')})
          : failure('UNAUTHENTICATED');
    });
    final error = await failureOf(build(link).send(_doc, authenticated: true));

    expect(error.code, 'UNAUTHENTICATED');
    expect(link.operations, ['Ping', 'RefreshToken', 'Ping']);
    expect(store.tokens, isNull);
    expect(expired, 1);
  });

  test('network failure during refresh keeps the tokens', () async {
    final link = FakeLink((r) {
      return r.operation.operationName == 'RefreshToken'
          ? unreachable()
          : failure('UNAUTHENTICATED');
    });
    final error = await failureOf(build(link).send(_doc, authenticated: true));

    expect(error.code, ApiException.network);
    expect(store.tokens, const Tokens(access: 'a1', refresh: 'r1'));
    expect(expired, 0);
  });

  test(
    'a refresh that finishes after logout does not restore the tokens',
    () async {
      final link = FakeLink((r) {
        if (r.operation.operationName != 'RefreshToken') {
          return failure('UNAUTHENTICATED');
        }
        store.tokens = null; // The user logged out while this was in flight.
        return ok({'refreshToken': tokensJson('a2', 'r2')});
      });
      final error = await failureOf(
        build(link).send(_doc, authenticated: true),
      );

      expect(error.code, 'UNAUTHENTICATED');
      expect(store.tokens, isNull);
      expect(link.operations, ['Ping', 'RefreshToken']);
    },
  );

  test('network failure surfaces the network code', () async {
    final link = FakeLink((_) => unreachable());
    final error = await failureOf(build(link).send(_doc));

    expect(error.code, ApiException.network);
  });

  test('server error codes pass through without a refresh', () async {
    final link = FakeLink((_) => failure('EMAIL_TAKEN'));
    final error = await failureOf(build(link).send(_doc));

    expect(error.code, 'EMAIL_TAKEN');
    expect(link.requests, hasLength(1));
  });

  test('authenticated without tokens fails without a request', () async {
    store.tokens = null;
    final link = FakeLink((_) => ok({}));
    final error = await failureOf(build(link).send(_doc, authenticated: true));

    expect(error.code, 'UNAUTHENTICATED');
    expect(link.requests, isEmpty);
  });

  test('keeps the server message of a GraphQL error', () async {
    final link = FakeLink(
      (_) => Response(
        errors: [
          GraphQLError(
            message: 'Height must be between 100 and 250',
            extensions: {'code': 'BAD_USER_INPUT'},
          ),
        ],
        response: {},
      ),
    );

    final e = await failureOf(build(link).send(_doc, authenticated: true));

    expect(e.code, 'BAD_USER_INPUT');
    expect(e.message, 'Height must be between 100 and 250');
  });

  test('a network failure has no server message', () async {
    final link = FakeLink((_) => unreachable());

    final e = await failureOf(build(link).send(_doc, authenticated: true));

    expect(e.message, isNull);
  });
}
