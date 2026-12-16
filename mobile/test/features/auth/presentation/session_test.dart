import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/auth/presentation/session.dart';

import '../../../support/fakes.dart';

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');
  late MemoryTokenStore store;

  setUp(() => store = MemoryTokenStore());

  late ApiClient api;

  Session build(FakeLink link) {
    api = apiClient(link, store);
    return Session(api: api, tokens: store);
  }

  Map<String, dynamic> authPayload() => {
    'user': userJson(name: 'Grace'),
    'tokens': tokensJson('a1', 'r1'),
  };

  group('restore', () {
    test('without tokens it is signed out and asks nothing', () async {
      final link = FakeLink((_) => ok({}));
      final session = build(link);
      await session.restore();

      expect(session.status, SessionStatus.signedOut);
      expect(link.requests, isEmpty);
    });

    test('valid tokens sign in with the user from me', () async {
      store.tokens = saved;
      final session = build(FakeLink((_) => ok({'me': userJson()})));
      await session.restore();

      expect(session.status, SessionStatus.signedIn);
      expect(session.user?.name, 'Ada');
    });

    test('an expired access token refreshes transparently', () async {
      store.tokens = saved;
      late final FakeLink link;
      link = FakeLink((r) {
        if (r.operation.operationName == 'RefreshToken') {
          return ok({'refreshToken': tokensJson('a2', 'r2')});
        }
        return link.bearerOf(r) == 'Bearer a2'
            ? ok({'me': userJson()})
            : failure('UNAUTHENTICATED');
      });
      final session = build(link);
      await session.restore();

      expect(session.status, SessionStatus.signedIn);
      expect(store.tokens?.access, 'a2');
    });

    test('rejected tokens are cleared and sign out', () async {
      store.tokens = saved;
      final session = build(FakeLink((_) => failure('UNAUTHENTICATED')));
      await session.restore();

      expect(session.status, SessionStatus.signedOut);
      expect(store.tokens, isNull);
    });

    test(
      'unreachable server is offline and keeps tokens, retry works',
      () async {
        store.tokens = saved;
        final link = FakeLink((_) => unreachable());
        final session = build(link);
        await session.restore();

        expect(session.status, SessionStatus.offline);
        expect(store.tokens, saved);

        link.handler = (_) => ok({'me': userJson()});
        await session.restore();
        expect(session.status, SessionStatus.signedIn);
      },
    );

    test('a server error is treated as offline, not as a sign out', () async {
      store.tokens = saved;
      final session = build(FakeLink((_) => failure('INTERNAL_SERVER_ERROR')));
      await session.restore();

      expect(session.status, SessionStatus.offline);
      expect(store.tokens, saved);
    });
  });

  test('login stores tokens and signs in', () async {
    final link = FakeLink((_) => ok({'login': authPayload()}));
    final session = build(link);
    await session.login('ada@example.com', 'secret-pass');

    expect(session.status, SessionStatus.signedIn);
    expect(session.user?.name, 'Grace');
    expect(store.tokens, saved);
    expect(link.requests.single.variables['input'], {
      'email': 'ada@example.com',
      'password': 'secret-pass',
    });
  });

  test('login failure throws and leaves the session signed out', () async {
    final session = build(FakeLink((_) => failure('INVALID_CREDENTIALS')));
    await session.restore();

    await expectLater(
      session.login('a@b.co', 'secret-pass'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'INVALID_CREDENTIALS',
        ),
      ),
    );
    expect(session.status, SessionStatus.signedOut);
    expect(store.tokens, isNull);
  });

  test('register sends the profile and signs in', () async {
    final link = FakeLink((_) => ok({'register': authPayload()}));
    final session = build(link);
    await session.register('Grace', 'g@example.com', 'secret-pass');

    expect(session.status, SessionStatus.signedIn);
    expect(link.requests.single.variables['input'], {
      'name': 'Grace',
      'email': 'g@example.com',
      'password': 'secret-pass',
    });
  });

  test('logout clears tokens and notifies listeners', () async {
    store.tokens = saved;
    final session = build(FakeLink((_) => ok({'me': userJson()})));
    await session.restore();
    var notified = 0;
    session.addListener(() => notified++);

    await session.logout();

    expect(session.status, SessionStatus.signedOut);
    expect(session.user, isNull);
    expect(store.tokens, isNull);
    expect(notified, greaterThan(0));
  });

  test('losing the session mid-use returns to signed out', () async {
    store.tokens = saved;
    var rejected = false;
    final link = FakeLink((_) {
      return rejected ? failure('UNAUTHENTICATED') : ok({'me': userJson()});
    });
    final session = build(link);
    await session.restore();
    expect(session.status, SessionStatus.signedIn);

    rejected = true;
    await expectLater(
      api.send('query Me { me { id } }', authenticated: true),
      throwsA(isA<ApiException>()),
    );
    expect(session.status, SessionStatus.signedOut);
    expect(session.user, isNull);
  });
}
