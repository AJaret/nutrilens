import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/features/auth/presentation/register_screen.dart';
import 'package:nutrilens/features/auth/presentation/session.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness h;

  Future<void> pumpRegister(WidgetTester tester, FakeLink link) async {
    h = Harness(link);
    await tester.pumpWidget(
      inApp(RegisterScreen(session: h.session, onLogin: () {})),
    );
  }

  Future<void> fill(
    WidgetTester tester, {
    String name = ' Grace ',
    String email = 'g@example.com',
    String password = 'secret-pass',
  }) async {
    await tester.enterText(field('Name'), name);
    await tester.enterText(field('Email'), email);
    await tester.enterText(field('Password'), password);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
  }

  final registerOk = {
    'register': {
      'user': userJson(name: 'Grace'),
      'tokens': tokensJson('a1', 'r1'),
    },
  };

  testWidgets('empty form shows validation errors', (tester) async {
    final link = FakeLink((_) => ok(registerOk));
    await pumpRegister(tester, link);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Use 8 to 128 characters.'), findsOneWidget);
    expect(link.requests, isEmpty);
  });

  testWidgets('an error clears as soon as its field is corrected', (
    tester,
  ) async {
    await pumpRegister(tester, FakeLink((_) => ok(registerOk)));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    await tester.enterText(field('Name'), 'Grace');
    await tester.pump();

    expect(find.text('Enter your name.'), findsNothing);
    expect(find.text('Enter your email.'), findsOneWidget);
  });

  testWidgets('enforces the backend length limits', (tester) async {
    final link = FakeLink((_) => ok(registerOk));
    await pumpRegister(tester, link);

    await fill(tester, name: '   ', password: 'a' * 7);
    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Use 8 to 128 characters.'), findsOneWidget);

    await fill(tester, name: 'n' * 121, password: 'a' * 129);
    expect(find.text('Use at most 120 characters.'), findsOneWidget);
    expect(find.text('Use 8 to 128 characters.'), findsOneWidget);
    expect(link.requests, isEmpty);

    await fill(tester, name: 'n' * 120, password: 'a' * 128);
    await tester.pumpAndSettle();
    expect(link.requests, hasLength(1));
  });

  testWidgets('submits the trimmed profile and signs in', (tester) async {
    final link = FakeLink((_) => ok(registerOk));
    await pumpRegister(tester, link);
    await h.session.restore();

    await fill(tester);
    await tester.pumpAndSettle();

    expect(link.requests.single.variables['input'], {
      'name': 'Grace',
      'email': 'g@example.com',
      'password': 'secret-pass',
    });
    expect(h.session.status, SessionStatus.signedIn);
  });

  testWidgets('a taken email is explained', (tester) async {
    await pumpRegister(tester, FakeLink((_) => failure('EMAIL_TAKEN')));

    await fill(tester);
    await tester.pumpAndSettle();

    expect(find.textContaining('already registered'), findsOneWidget);
  });

  testWidgets('server-side input rejection is explained', (tester) async {
    await pumpRegister(tester, FakeLink((_) => failure('BAD_USER_INPUT')));

    await fill(tester);
    await tester.pumpAndSettle();

    expect(find.text('Please check the details you entered.'), findsOneWidget);
  });

  testWidgets('no double submit while in flight', (tester) async {
    final gate = Completer<void>();
    final link = FakeLink((_) async {
      await gate.future;
      return ok(registerOk);
    });
    await pumpRegister(tester, link);
    await h.session.restore();

    await fill(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(link.requests, hasLength(1));

    gate.complete();
    await tester.pumpAndSettle();
  });
}
