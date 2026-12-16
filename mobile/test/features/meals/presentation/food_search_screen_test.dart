import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/food_search_screen.dart';

import '../../../support/meals.dart';

void main() {
  late FakeMeals meals;
  DraftItem? picked;

  setUp(() {
    meals = FakeMeals()..onSearch = (_) async => [egg, rice];
    picked = null;
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    usePhone(tester, size);
    await tester.pumpWidget(
      mealsApp(
        meals,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await Navigator.of(context)
                .push<DraftItem>(
                  MaterialPageRoute(builder: (_) => const FoodSearchScreen()),
                ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder grams() => find.widgetWithText(TextFormField, 'Grams');

  testWidgets('opens with a focused, labelled field and the default list', (
    tester,
  ) async {
    await open(tester);

    expect(find.widgetWithText(TextField, 'Search foods'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isTrue);
    expect(meals.searches, ['']);
    expect(find.text('Egg, boiled'), findsOneWidget);
    expect(find.text('155 kcal per 100 g'), findsOneWidget);
    expect(find.text('Food data: USDA FoodData Central'), findsOneWidget);
  });

  testWidgets('searches after a pause in typing', (tester) async {
    await open(tester);

    await tester.enterText(find.byType(TextField), 'rice');
    await tester.pump(const Duration(milliseconds: 299));
    expect(meals.searches, ['']);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(meals.searches, ['', 'rice']);
  });

  testWidgets('shows a spinner while searching', (tester) async {
    final gate = Completer<List<Food>>();
    meals.onSearch = (_) => gate.future;
    await tester.pumpWidget(mealsApp(meals, const FoodSearchScreen()));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.complete([egg]);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('no results is calm and hints at English names', (tester) async {
    meals.onSearch = (_) async => [];
    await open(tester);

    expect(find.text('No foods found.'), findsOneWidget);
    expect(find.text('Food names are in English.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a failed search offers a retry', (tester) async {
    meals.onSearch = (_) async =>
        throw const ApiException(ApiException.network);
    await open(tester);

    expect(find.text('Try again'), findsOneWidget);

    meals.onSearch = (_) async => [egg];
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Egg, boiled'), findsOneWidget);
  });

  testWidgets('choosing a food asks for grams and returns it', (tester) async {
    await open(tester);

    await chooseFood(tester, 'Egg, boiled', '150,5');

    expect(find.byType(FoodSearchScreen), findsNothing);
    expect(picked!.food.id, 'f1');
    expect(picked!.grams, 150.5);
  });

  for (final (text, valid) in [
    ('0.1', true),
    ('5000', true),
    ('0.09', false),
    ('5000.1', false),
    ('0', false),
    ('', false),
    ('abc', false),
    ('1e2', false),
  ]) {
    testWidgets('$text grams is ${valid ? 'accepted' : 'refused'}', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Egg, boiled'));
      await tester.pumpAndSettle();

      await tester.enterText(grams(), text);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(picked != null, valid);
      expect(
        find.text('Enter grams from 0.1 to 5000.'),
        valid ? findsNothing : findsOneWidget,
      );
    });
  }

  testWidgets('cancelling the grams question keeps searching', (tester) async {
    await open(tester);
    await tester.tap(find.text('Egg, boiled'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(FoodSearchScreen), findsOneWidget);
    expect(picked, isNull);
  });

  testWidgets('a long food name wraps on a small screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    meals.onSearch = (_) async => [
      Food(
        id: 'x',
        name: 'Very long food name ' * 6,
        servingSize: 100,
        servingUnit: 'g',
        calories: 1,
      ),
    ];
    await open(tester, size: const Size(320, 568));

    expect(tester.takeException(), isNull);
  });
}
