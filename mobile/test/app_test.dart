import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/main.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');

  Future<Harness> pumpApp(
    WidgetTester tester,
    FakeLink link, {
    Tokens? tokens,
  }) async {
    final h = Harness(link)..store.tokens = tokens;
    await tester.pumpWidget(
      NutriLensApp(repository: h.repository, session: h.session),
    );
    return h;
  }

  testWidgets('shows a spinner while the session loads', (tester) async {
    await pumpApp(tester, FakeLink((_) => ok({})));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a stored session lands on home with a greeting', (tester) async {
    final h = await pumpApp(
      tester,
      FakeLink((_) => ok({'me': userJson(name: 'Grace')})),
      tokens: saved,
    );
    await h.session.restore();
    await tester.pumpAndSettle();

    expect(find.text('Hi, Grace'), findsOneWidget);
  });

  testWidgets('log out returns to the login screen', (tester) async {
    final h = await pumpApp(
      tester,
      FakeLink((_) => ok({'me': userJson()})),
      tokens: saved,
    );
    await h.session.restore();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(h.store.tokens, isNull);
  });

  testWidgets('signed out users can switch between login and register', (
    tester,
  ) async {
    final h = await pumpApp(tester, FakeLink((_) => ok({})));
    await h.session.restore();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);

    await tester.ensureVisible(
      find.text('I already have an account', skipOffstage: false),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('I already have an account'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });

  testWidgets('offline keeps tokens and retry recovers', (tester) async {
    final link = FakeLink((_) => unreachable());
    final h = await pumpApp(tester, link, tokens: saved);
    await h.session.restore();
    await tester.pumpAndSettle();

    expect(find.text('Try again'), findsOneWidget);
    expect(h.store.tokens, saved);

    link.handler = (_) => ok({'me': userJson()});
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(h.session.state, isA<SessionSignedIn>());
  });

  testWidgets('logging in swaps the screen without errors', (tester) async {
    final h = await pumpApp(
      tester,
      FakeLink(
        (_) => ok({
          'login': {'user': userJson(), 'tokens': tokensJson('a1', 'r1')},
        }),
      ),
    );
    await h.session.restore();
    await tester.pumpAndSettle();

    await tester.enterText(field('Email'), 'ada@example.com');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed login keeps the typed email and never shows the '
      'loading screen', (tester) async {
    final gate = Completer<void>();
    final h = await pumpApp(
      tester,
      FakeLink((_) async {
        await gate.future;
        return failure('INVALID_CREDENTIALS');
      }),
    );
    await h.session.restore();
    await tester.pumpAndSettle();

    await tester.enterText(field('Email'), 'ada@example.com');
    await tester.enterText(field('Password'), 'wrong-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(h.session.state, isA<SessionSignedOut>());
    expect(find.text('ada@example.com'), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.text('ada@example.com'), findsOneWidget);
    expect(find.text('Incorrect email or password.'), findsOneWidget);
  });
}
