import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_cubit.dart';

import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/meal_server.dart';
import 'support/meals.dart';

enum Screen {
  login,
  register,
  home,
  offline,
  homeMeals,
  addMeal,
  foodSearch,
  grams,
  goal,
  pace,
  about,
  body,
  activity,
  result,
}

/// The onboarding screens, by the step they show.
final _onboarding = {
  Screen.goal: OnboardingStep.goal,
  Screen.pace: OnboardingStep.pace,
  Screen.about: OnboardingStep.about,
  Screen.body: OnboardingStep.body,
  Screen.activity: OnboardingStep.activity,
  Screen.result: OnboardingStep.result,
};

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
    void resize(Size size, double textScale) {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
    }

    // Answering needs every button on screen, so walk on a roomy one.
    resize(const Size(390, 844), 1);
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    final offline = screen == Screen.offline;
    final onboarding = _onboarding[screen];
    final server = MealServer(
      other: (_) => offline
          ? unreachable()
          : ok({
              ...account(name: name, onboarded: onboarding == null),
              'saveProfile': {'goal': goalJson()},
            }),
    );
    // Long names are the hard case for every meal screen.
    server.foods.insert(0, {
      'id': 'f3',
      'name': 'Very long food name that keeps going ' * 3,
      'servingSize': 100,
      'servingUnit': 'g',
      'calories': 1234,
    });
    if (screen == Screen.homeMeals) {
      for (final type in ['BREAKFAST', 'LUNCH']) {
        server.add('Bearer a1', {
          'id': type,
          'mealType': type,
          'calories': 1234.5,
          'items': [
            {
              'foodName': 'Very long food name that keeps going ' * 3,
              'quantity': 1234.5,
            },
            {'foodName': 'Egg, boiled', 'quantity': 100},
          ],
        });
      }
    }
    final h = Harness(FakeLink(server.call));
    final mealScreens = {
      Screen.home,
      Screen.homeMeals,
      Screen.addMeal,
      Screen.foodSearch,
      Screen.grams,
    };
    if (mealScreens.contains(screen) || offline || onboarding != null) {
      h.store.tokens = saved;
    }
    await tester.pumpWidget(h.app());
    await h.session.restore();
    await tester.pumpAndSettle();
    if (screen == Screen.register) {
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
    }
    if (onboarding != null) await walkTo(tester, onboarding);
    if (screen.index >= Screen.addMeal.index &&
        screen.index <= Screen.grams.index) {
      await tester.tap(find.text('Add meal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add food'));
      await tester.pumpAndSettle();
      if (screen == Screen.addMeal) {
        await chooseFood(tester, 'Egg, boiled', '150');
        await tester.tap(find.text('Add food'));
        await tester.pumpAndSettle();
        await chooseFood(
          tester,
          'Very long food name that keeps going ' * 3,
          '1234.5',
        );
      }
      if (screen == Screen.grams) {
        await tester.tap(find.text('Egg, boiled'));
        await tester.pumpAndSettle();
      }
    }
    resize(size, textScale);
    await tester.pumpAndSettle();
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

  testWidgets('the goal shows on home', (tester) async {
    await pumpScreen(tester, Screen.home);

    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);
  });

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
    expect(find.text('Add your first meal.'), findsOneWidget);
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

  testWidgets('onboarding errors stay readable on every page colour', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, Screen.body);
    await tester.enterText(field('Height (cm)'), '99');
    await tester.tap(continueButton());
    await tester.pump();

    expect(find.text('Height must be between 100 and 250 cm.'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('height and weight stay reachable with the keyboard up', (
    tester,
  ) async {
    await pumpScreen(tester, Screen.body, size: const Size(320, 568));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    await tester.ensureVisible(continueButton());
    await tester.pumpAndSettle();
    final rect = tester.getRect(continueButton());
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(568 - 300));

    await tester.tap(continueButton());
    await tester.pump();
    expect(find.text('Enter your height in cm.'), findsOneWidget);
  });

  testWidgets('the food search field stays visible with the keyboard up', (
    tester,
  ) async {
    await pumpScreen(tester, Screen.foodSearch, size: const Size(320, 568));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.byType(TextField));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(568 - 300));
  });

  testWidgets('the grams question stays reachable with the keyboard up', (
    tester,
  ) async {
    await pumpScreen(tester, Screen.grams, size: const Size(320, 568));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final rect = tester.getRect(find.text('Add'));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(568 - 300));
  });
}
