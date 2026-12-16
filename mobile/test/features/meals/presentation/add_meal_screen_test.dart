import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/add_meal_screen.dart';

import '../../../support/meals.dart';

final longName = List.filled(5, 'Very long food name').join(' ');

void main() {
  late FakeMeals meals;

  setUp(() {
    meals = FakeMeals()..onSearch = (_) async => [egg, rice];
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
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AddMealScreen()),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> addFood(WidgetTester tester, [String grams = '150']) async {
    await tester.ensureVisible(find.text('Add food'));
    await tester.tap(find.text('Add food'));
    await tester.pumpAndSettle();
    await chooseFood(tester, 'Egg, boiled', grams);
  }

  Finder save() => find.widgetWithText(FilledButton, 'Save meal');

  testWidgets('save needs at least one food', (tester) async {
    await open(tester);

    expect(tester.widget<FilledButton>(save()).onPressed, isNull);

    await addFood(tester);

    expect(tester.widget<FilledButton>(save()).onPressed, isNotNull);
  });

  testWidgets('a chosen food shows its grams and can be removed', (
    tester,
  ) async {
    await open(tester);
    await addFood(tester, '150,5');

    expect(find.text('Egg, boiled'), findsOneWidget);
    expect(find.text('150.5 g'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Egg, boiled'));
    await tester.pumpAndSettle();

    expect(find.text('Egg, boiled'), findsNothing);
  });

  testWidgets('saving sends the type and foods, then closes and reports', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Dinner'));
    await addFood(tester);

    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(meals.saved, hasLength(1));
    expect(find.byType(AddMealScreen), findsNothing);
  });

  testWidgets('a failed save keeps the draft and shows the error', (
    tester,
  ) async {
    meals.onSave = (_, _, _) async =>
        throw const ApiException(ApiException.network);
    await open(tester);
    await addFood(tester);

    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(
      find.text("Can't reach the server. Check your connection and try again."),
      findsOneWidget,
    );
    expect(find.text('Egg, boiled'), findsOneWidget);

    meals.onSave = (_, _, _) async {};
    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(meals.saved.first, meals.saved.last);
    expect(find.byType(AddMealScreen), findsNothing);
  });

  testWidgets('system back cannot leave while saving', (tester) async {
    final gate = Completer<void>();
    meals.onSave = (_, _, _) => gate.future;
    await open(tester);
    await addFood(tester);
    await tester.tap(save());
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(AddMealScreen), findsOneWidget);
    expect(find.text('Discard this meal?'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AddMealScreen), findsNothing);
  });

  testWidgets('leaving with no foods needs no question', (tester) async {
    await open(tester);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(AddMealScreen), findsNothing);
  });

  testWidgets('leaving with foods asks, and keeping stays', (tester) async {
    await open(tester);
    await addFood(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this meal?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byType(AddMealScreen), findsOneWidget);
    expect(find.text('Egg, boiled'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(AddMealScreen), findsNothing);
    expect(meals.saved, isEmpty);
  });

  testWidgets('at 30 foods Add food is disabled', (tester) async {
    await open(tester);
    for (var i = 0; i < 30; i++) {
      await addFood(tester, '10');
    }

    await tester.ensureVisible(find.text('Add food'));
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Add food'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Egg, boiled'), findsNWidgets(30));
  });

  testWidgets('every meal type can be chosen', (tester) async {
    await open(tester);

    for (final type in MealType.values) {
      await tester.tap(find.text(type.label));
      await tester.pump();
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, type.label))
            .selected,
        isTrue,
      );
    }
  });

  testWidgets('works on a small screen with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    meals.onSearch = (_) async => [
      Food(
        id: 'x',
        name: longName,
        servingSize: 100,
        servingUnit: 'g',
        calories: 1,
      ),
    ];
    await open(tester, size: const Size(320, 568));
    await tester.ensureVisible(find.text('Add food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add food'));
    await tester.pumpAndSettle();
    await chooseFood(tester, longName, '20');

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(save());
    await tester.pumpAndSettle();
    expect(save(), findsOneWidget);
  });
}
