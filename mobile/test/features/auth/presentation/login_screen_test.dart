import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/features/auth/presentation/login_screen.dart';
import 'package:nutrilens/features/auth/presentation/session.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness h;
  var openedRegister = 0;

  Future<void> pumpLogin(WidgetTester tester, FakeLink link) async {
    h = Harness(link);
    openedRegister = 0;
    await tester.pumpWidget(
      inApp(
        LoginScreen(session: h.session, onRegister: () => openedRegister++),
      ),
    );
  }

  Future<void> fillAndSubmit(WidgetTester tester) async {
    await tester.enterText(field('Email'), '  ada@example.com ');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
  }

  final loginOk = {
    'login': {'user': userJson(), 'tokens': tokensJson('a1', 'r1')},
  };

  testWidgets('empty form shows validation errors and sends nothing', (
    tester,
  ) async {
    final link = FakeLink((_) => ok(loginOk));
    await pumpLogin(tester, link);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);
    expect(link.requests, isEmpty);
  });

  testWidgets('rejects a malformed email', (tester) async {
    final link = FakeLink((_) => ok(loginOk));
    await pumpLogin(tester, link);

    await tester.enterText(field('Email'), 'not-an-email');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(find.text('Enter a valid email.'), findsOneWidget);
    expect(link.requests, isEmpty);
  });

  testWidgets('submits the trimmed email and signs in', (tester) async {
    final link = FakeLink((_) => ok(loginOk));
    await pumpLogin(tester, link);
    await h.session.restore();

    await fillAndSubmit(tester);
    await tester.pumpAndSettle();

    expect(link.requests.single.variables['input'], {
      'email': 'ada@example.com',
      'password': 'secret-pass',
    });
    expect(h.session.status, SessionStatus.signedIn);
  });

  testWidgets('wrong credentials show a clear message and re-enable submit', (
    tester,
  ) async {
    await pumpLogin(tester, FakeLink((_) => failure('INVALID_CREDENTIALS')));

    await fillAndSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.text('Incorrect email or password.'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('network failure is explained, not leaked', (tester) async {
    await pumpLogin(tester, FakeLink((_) => unreachable()));

    await fillAndSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining("Can't reach the server"), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('submit is disabled with a spinner while in flight', (
    tester,
  ) async {
    final gate = Completer<void>();
    final link = FakeLink((_) async {
      await gate.future;
      return ok(loginOk);
    });
    await pumpLogin(tester, link);
    await h.session.restore();

    await fillAndSubmit(tester);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();
    expect(link.requests, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();
    expect(link.requests, hasLength(1));
  });

  testWidgets('leaving the screen mid-request does not crash', (tester) async {
    final gate = Completer<void>();
    await pumpLogin(
      tester,
      FakeLink((_) async {
        await gate.future;
        return failure('INVALID_CREDENTIALS');
      }),
    );

    await fillAndSubmit(tester);
    await tester.pump();
    await tester.pumpWidget(inApp(const SizedBox()));
    gate.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('password visibility can be toggled', (tester) async {
    await pumpLogin(tester, FakeLink((_) => ok(loginOk)));

    expect(obscured(tester, 'Password'), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured(tester, 'Password'), isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);
  });

  testWidgets('offers the way to the register screen', (tester) async {
    await pumpLogin(tester, FakeLink((_) => ok(loginOk)));

    await tester.tap(find.text('Create an account'));

    expect(openedRegister, 1);
  });
}
