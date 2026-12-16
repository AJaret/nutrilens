import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/meals/data/graphql_meal_repository.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

const _egg = Food(
  id: 'f1',
  name: 'Egg, boiled',
  servingSize: 100,
  servingUnit: 'g',
  calories: 155,
);

void main() {
  late FakeLink link;
  late GraphqlMealRepository repository;

  void build(Response Function(Request) handler, {DateTime? now}) {
    link = FakeLink(handler);
    final h = Harness(link)
      ..store.tokens = const Tokens(access: 'a1', refresh: 'r1');
    repository = GraphqlMealRepository(
      api: h.api,
      clock: () => now ?? DateTime.utc(2026, 12, 16, 9, 30),
    );
  }

  group('searchFoods', () {
    test('sends the text and parses foods', () async {
      build(
        (_) => ok({
          'foods': [
            {
              'id': 'f1',
              'name': 'Egg, boiled',
              'servingSize': 100,
              'servingUnit': 'g',
              'calories': 155.4,
            },
          ],
        }),
      );

      final foods = await repository.searchFoods('egg');

      expect(link.operations, ['Foods']);
      expect(link.requests.single.variables, {'search': 'egg'});
      expect(link.bearerOf(link.requests.single), 'Bearer a1');
      expect(foods.single.name, 'Egg, boiled');
      expect(foods.single.servingSize, 100.0);
      expect(foods.single.servingUnit, 'g');
      expect(foods.single.calories, 155.4);
    });

    test('fails with the API error', () {
      build((_) => unreachable());

      expect(
        repository.searchFoods(''),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NETWORK')),
      );
    });
  });

  group('today', () {
    test('asks for meals without a date and parses them', () async {
      build(
        (_) => ok({
          'meals': [
            {
              'id': 'm1',
              'mealType': 'LUNCH',
              'calories': 310,
              'items': [
                {'foodName': 'Egg, boiled', 'quantity': 200},
                {'foodName': 'Rice', 'quantity': 150.5},
              ],
            },
          ],
        }),
      );

      final meals = await repository.today();

      expect(link.operations, ['Meals']);
      expect(link.requests.single.variables, isEmpty);
      final meal = meals.single;
      expect(meal.id, 'm1');
      expect(meal.type, MealType.lunch);
      expect(meal.calories, 310.0);
      expect(meal.items.map((i) => i.foodName), ['Egg, boiled', 'Rice']);
      expect(meal.items.map((i) => i.quantity), [200.0, 150.5]);
    });
  });

  group('save', () {
    test('sends the id, type, UTC time and items', () async {
      // A local time has no offset on the wire, which the server rejects.
      build(
        (_) => ok({
          'createMeal': {'id': 'x'},
        }),
      );

      await repository.save('meal-id', MealType.dinner, [
        const DraftItem(food: _egg, grams: 150.5),
      ]);

      expect(link.operations, ['CreateMeal']);
      expect(link.requests.single.variables, {
        'id': 'meal-id',
        'input': {
          'mealType': 'DINNER',
          'consumedAt': '2026-12-16T09:30:00.000Z',
          'items': [
            {'foodId': 'f1', 'quantity': 150.5},
          ],
        },
      });
    });

    test('converts a local clock to UTC', () async {
      final local = DateTime(2026, 12, 16, 9, 30);
      build(
        (_) => ok({
          'createMeal': {'id': 'x'},
        }),
        now: local,
      );

      await repository.save('m', MealType.snack, [
        const DraftItem(food: _egg, grams: 10),
      ]);

      final sent = link.requests.single.variables['input'] as Map;
      expect(sent['consumedAt'], local.toUtc().toIso8601String());
      expect(sent['consumedAt'], endsWith('Z'));
    });
  });

  test('delete sends the id', () async {
    build((_) => ok({'deleteMeal': true}));

    await repository.delete('m1');

    expect(link.operations, ['DeleteMeal']);
    expect(link.requests.single.variables, {'id': 'm1'});
  });

  group('defaultMealType', () {
    for (final (hour, type) in [
      (0, MealType.snack),
      (3, MealType.snack),
      (4, MealType.breakfast),
      (10, MealType.breakfast),
      (11, MealType.lunch),
      (15, MealType.lunch),
      (16, MealType.snack),
      (18, MealType.snack),
      (19, MealType.dinner),
      (23, MealType.dinner),
    ]) {
      test('$hour o\'clock is $type', () {
        expect(defaultMealType(DateTime(2026, 1, 1, hour)), type);
      });
    }
  });
}
