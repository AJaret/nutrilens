import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';

const _foodsDocument = '''
query Foods(\$search: String!) {
  foods(search: \$search) { id name servingSize servingUnit calories }
}
''';

const _mealsDocument = '''
query Meals {
  meals { id mealType calories items { foodName quantity } }
}
''';

const _createDocument = '''
mutation CreateMeal(\$id: ID!, \$input: MealInput!) {
  createMeal(id: \$id, input: \$input) { id }
}
''';

const _deleteDocument = '''
mutation DeleteMeal(\$id: ID!) { deleteMeal(id: \$id) }
''';

class GraphqlMealRepository implements MealRepository {
  GraphqlMealRepository({required this._api, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final ApiClient _api;
  final DateTime Function() _clock;

  @override
  Future<List<Food>> searchFoods(String search) async {
    final data = await _api.send(
      _foodsDocument,
      variables: {'search': search},
      authenticated: true,
    );
    return [
      for (final json in data['foods'] as List)
        Food(
          id: json['id'] as String,
          name: json['name'] as String,
          servingSize: (json['servingSize'] as num).toDouble(),
          servingUnit: json['servingUnit'] as String,
          calories: (json['calories'] as num).toDouble(),
        ),
    ];
  }

  @override
  Future<List<Meal>> today() async {
    final data = await _api.send(_mealsDocument, authenticated: true);
    return [
      for (final json in data['meals'] as List)
        Meal(
          id: json['id'] as String,
          type: MealType.values.byName(
            (json['mealType'] as String).toLowerCase(),
          ),
          calories: (json['calories'] as num).toDouble(),
          items: [
            for (final item in json['items'] as List)
              MealItem(
                foodName: item['foodName'] as String,
                quantity: (item['quantity'] as num).toDouble(),
              ),
          ],
        ),
    ];
  }

  @override
  Future<void> save(String id, MealType type, List<DraftItem> items) async {
    await _api.send(
      _createDocument,
      authenticated: true,
      variables: {
        'id': id,
        'input': {
          'mealType': type.name.toUpperCase(),
          // A local DateTime would go out without an offset, which the server
          // rejects.
          'consumedAt': _clock().toUtc().toIso8601String(),
          'items': [
            for (final item in items)
              {'foodId': item.food.id, 'quantity': item.grams},
          ],
        },
      },
    );
  }

  @override
  Future<void> delete(String id) async {
    await _api.send(
      _deleteDocument,
      variables: {'id': id},
      authenticated: true,
    );
  }
}
