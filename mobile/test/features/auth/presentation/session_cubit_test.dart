import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');

  Harness build(FakeLink link, {Tokens? tokens}) =>
      Harness(link)..store.tokens = tokens;

  Map<String, dynamic> authPayload() => {
    'user': userJson(name: 'Grace'),
    'tokens': tokensJson('a1', 'r1'),
  };

  String nameOf(SessionState state) => (state as SessionSignedIn).user.name;

  group('restore', () {
    test('without tokens it is signed out and asks nothing', () async {
      final link = FakeLink((_) => ok({}));
      final h = build(link);
      await h.session.restore();

      expect(h.session.state, isA<SessionSignedOut>());
      expect(link.requests, isEmpty);
    });

    test('valid tokens sign in with the user from me', () async {
      final h = build(FakeLink((_) => ok({'me': userJson()})), tokens: saved);
      await h.session.restore();

      expect(h.session.state, isA<SessionSignedIn>());
      expect(nameOf(h.session.state), 'Ada');
    });

    test('an expired access token refreshes transparently', () async {
      late final FakeLink link;
      link = FakeLink((r) {
        if (r.operation.operationName == 'RefreshToken') {
          return ok({'refreshToken': tokensJson('a2', 'r2')});
        }
        return link.bearerOf(r) == 'Bearer a2'
            ? ok({'me': userJson()})
            : failure('UNAUTHENTICATED');
      });
      final h = build(link, tokens: saved);
      await h.session.restore();

      expect(h.session.state, isA<SessionSignedIn>());
      expect(h.store.tokens?.access, 'a2');
    });

    test('rejected tokens are cleared and sign out', () async {
      final h = build(
        FakeLink((_) => failure('UNAUTHENTICATED')),
        tokens: saved,
      );
      await h.session.restore();

      expect(h.session.state, isA<SessionSignedOut>());
      expect(h.store.tokens, isNull);
    });

    test(
      'unreachable server is offline and keeps tokens, retry works',
      () async {
        final link = FakeLink((_) => unreachable());
        final h = build(link, tokens: saved);
        await h.session.restore();

        expect(h.session.state, isA<SessionOffline>());
        expect(h.store.tokens, saved);

        link.handler = (_) => ok({'me': userJson()});
        await h.session.restore();
        expect(h.session.state, isA<SessionSignedIn>());
      },
    );

    test('a server error is treated as offline, not as a sign out', () async {
      final h = build(
        FakeLink((_) => failure('INTERNAL_SERVER_ERROR')),
        tokens: saved,
      );
      await h.session.restore();

      expect(h.session.state, isA<SessionOffline>());
      expect(h.store.tokens, saved);
    });
  });

  test('login stores tokens and signs in', () async {
    final link = FakeLink((_) => ok({'login': authPayload()}));
    final h = build(link);
    await h.repository.login('ada@example.com', 'secret-pass');

    expect(h.session.state, isA<SessionSignedIn>());
    expect(nameOf(h.session.state), 'Grace');
    expect(h.store.tokens, saved);
    expect(link.requests.single.variables['input'], {
      'email': 'ada@example.com',
      'password': 'secret-pass',
    });
  });

  test('login failure throws and leaves the session signed out', () async {
    final h = build(FakeLink((_) => failure('INVALID_CREDENTIALS')));
    await h.session.restore();

    await expectLater(
      h.repository.login('a@b.co', 'secret-pass'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.code,
          'code',
          'INVALID_CREDENTIALS',
        ),
      ),
    );
    expect(h.session.state, isA<SessionSignedOut>());
    expect(h.store.tokens, isNull);
  });

  test('register sends the profile and signs in', () async {
    final link = FakeLink((_) => ok({'register': authPayload()}));
    final h = build(link);
    await h.repository.register('Grace', 'g@example.com', 'secret-pass');

    expect(h.session.state, isA<SessionSignedIn>());
    expect(link.requests.single.variables['input'], {
      'name': 'Grace',
      'email': 'g@example.com',
      'password': 'secret-pass',
    });
  });

  test('logout clears tokens and emits the signed out state', () async {
    final h = build(FakeLink((_) => ok({'me': userJson()})), tokens: saved);
    await h.session.restore();
    final emitted = <SessionState>[];
    h.session.stream.listen(emitted.add);

    await h.session.logout();
    await pumpEventQueue();

    expect(h.session.state, isA<SessionSignedOut>());
    expect(h.store.tokens, isNull);
    expect(emitted, isNotEmpty);
  });

  test('losing the session mid-use returns to signed out', () async {
    var rejected = false;
    final h = build(
      FakeLink((_) {
        return rejected ? failure('UNAUTHENTICATED') : ok({'me': userJson()});
      }),
      tokens: saved,
    );
    await h.session.restore();
    expect(h.session.state, isA<SessionSignedIn>());

    rejected = true;
    await expectLater(
      h.api.send('query Me { me { id } }', authenticated: true),
      throwsA(isA<ApiException>()),
    );
    expect(h.session.state, isA<SessionSignedOut>());
  });

  test('closing the cubit stops it listening to the repository', () async {
    final h = build(FakeLink((_) => ok({'login': authPayload()})));
    await h.session.restore();
    await h.session.close();

    await h.repository.login('ada@example.com', 'secret-pass');

    expect(h.session.state, isA<SessionSignedOut>());
  });
}
