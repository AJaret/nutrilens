import 'package:nutrilens/features/meals/domain/meal.dart';

/// Failures throw an `ApiException`.
abstract interface class MealRepository {
  /// An empty [search] returns the default list.
  Future<List<Food>> searchFoods(String search);

  /// Today's meals; the server decides the day from the profile timezone.
  Future<List<Meal>> today();

  /// Saving an [id] the server already has updates that meal, so a retry
  /// after a lost response cannot log it twice.
  Future<void> save(String id, MealType type, List<DraftItem> items);

  Future<void> delete(String id);
}
