import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/main.dart';

import 'support/fakes.dart';
import 'support/harness.dart';

enum Screen { login, register, home, offline }

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');

  setUpAll(() async {
    final sora = FontLoader('Sora')
      ..addFont(
        Future.value(
          ByteData.sublistView(File('assets/fonts/Sora.ttf').readAsBytesSync()),
        ),
      );
    await sora.load();
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    Screen screen, {
    Size size = const Size(390, 844),
    double textScale = 1,
    String name = 'Ada',
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    final offline = screen == Screen.offline;
    final h = Harness(
      FakeLink(
        (_) => offline ? unreachable() : ok({'me': userJson(name: name)}),
      ),
    );
    if (screen == Screen.home || offline) h.store.tokens = saved;
    await tester.pumpWidget(
      NutriLensApp(repository: h.repository, session: h.session),
    );
    await h.session.restore();
    await tester.pumpAndSettle();
    if (screen == Screen.register) {
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
    }
  }

  final sizes = {
    'small, text scale 2': (const Size(320, 568), 2.0),
    'phone': (const Size(390, 844), 1.0),
  };

  for (final screen in Screen.values) {
    for (final MapEntry(key: label, value: (size, scale)) in sizes.entries) {
      testWidgets('${screen.name} fits on a $label screen', (tester) async {
        await pumpScreen(tester, screen, size: size, textScale: scale);

        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('${screen.name} meets the accessibility guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, screen);

      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  testWidgets('field errors stay readable on the form background', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, Screen.login);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(find.text('Enter your email.'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('home explains that the glass is empty', (tester) async {
    await pumpScreen(tester, Screen.home);

    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(find.text('Your glass is empty'), findsOneWidget);
    expect(find.text('Meal logging is coming soon.'), findsOneWidget);
  });

  testWidgets('text is set in Sora', (tester) async {
    await pumpScreen(tester, Screen.home);

    final paragraph = tester.renderObject<RenderParagraph>(
      find.text('Hi, Ada'),
    );
    expect(paragraph.text.style?.fontFamily, 'Sora');
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('home survives a 120 character name at scale $scale', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        Screen.home,
        size: const Size(320, 568),
        textScale: scale,
        name: 'W' * 120,
      );

      expect(tester.takeException(), isNull);
      // Off screen until scrolled to, so only findable without onstage filter.
      final logOut = find.text('Log out', skipOffstage: false);
      await tester.ensureVisible(logOut);
      await tester.pumpAndSettle();
      expect(find.text('Log out'), findsOneWidget);
    });
  }

  for (final screen in [Screen.login, Screen.register]) {
    testWidgets('${screen.name} submit stays reachable with the keyboard up', (
      tester,
    ) async {
      await pumpScreen(tester, screen, size: const Size(320, 568));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(FilledButton));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(FilledButton));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(568 - 300));

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(find.text('Enter your email.'), findsOneWidget);
    });
  }
}
