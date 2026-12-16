import 'package:graphql_flutter/graphql_flutter.dart';

import 'fakes.dart';

/// A tiny API for foods and meals, one meal list per bearer token. Anything
/// else goes to [other].
class MealServer {
  MealServer({Response Function(Request)? other})
    : other = other ?? ((_) => ok(account()));

  final Response Function(Request) other;

  final foods = <Map<String, dynamic>>[
    {
      'id': 'f1',
      'name': 'Egg, boiled',
      'servingSize': 100,
      'servingUnit': 'g',
      'calories': 155,
    },
    {
      'id': 'f2',
      'name': 'Rice, white, cooked',
      'servingSize': 100,
      'servingUnit': 'g',
      'calories': 130,
    },
  ];

  final _meals = <String, Map<String, Map<String, dynamic>>>{};

  /// Stores the next meal, then fails as if the reply never arrived.
  bool loseNextSave = false;

  /// Ids of every createMeal, in order.
  final saves = <String>[];

  List<Map<String, dynamic>> mealsOf(String bearer) => [
    ...?_meals[bearer]?.values,
  ];

  void add(String bearer, Map<String, dynamic> meal) =>
      (_meals[bearer] ??= {})[meal['id'] as String] = meal;

  /// Drops every meal of [bearer] without telling the client.
  void forget(String bearer) => _meals[bearer]?.clear();

  Response call(Request request) {
    final bearer =
        request.context.entry<HttpLinkHeaders>()?.headers['Authorization'] ??
        '';
    final mine = _meals.putIfAbsent(bearer, () => {});
    final vars = request.variables;
    switch (request.operation.operationName) {
      case 'Foods':
        final text = (vars['search'] as String).toLowerCase();
        return ok({
          'foods': [
            for (final f in foods)
              if ((f['name'] as String).toLowerCase().contains(text)) f,
          ],
        });
      case 'Meals':
        return ok({
          'meals': [...mine.values],
        });
      case 'CreateMeal':
        final id = vars['id'] as String;
        final input = vars['input'] as Map<String, dynamic>;
        saves.add(id);
        var calories = 0.0;
        final items = <Map<String, dynamic>>[];
        for (final item in input['items'] as List) {
          final food = foods.firstWhere((f) => f['id'] == item['foodId']);
          final grams = item['quantity'] as num;
          calories += (food['calories'] as num) * grams / 100;
          items.add({'foodName': food['name'], 'quantity': grams});
        }
        mine[id] = {
          'id': id,
          'mealType': input['mealType'],
          'calories': calories,
          'items': items,
        };
        if (loseNextSave) {
          loseNextSave = false;
          unreachable();
        }
        return ok({
          'createMeal': {'id': id},
        });
      case 'DeleteMeal':
        return mine.remove(vars['id']) == null
            ? failure('NOT_FOUND')
            : ok({'deleteMeal': true});
      default:
        return other(request);
    }
  }
}
