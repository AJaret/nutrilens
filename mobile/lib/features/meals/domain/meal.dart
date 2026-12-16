const maxMealItems = 30;

enum MealType {
  breakfast,
  lunch,
  dinner,
  snack;

  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
}

/// Breakfast before 11, lunch before 16, a snack before 19, else dinner; the
/// small hours count as a snack.
MealType defaultMealType(DateTime now) => switch (now.hour) {
  < 4 => MealType.snack,
  < 11 => MealType.breakfast,
  < 16 => MealType.lunch,
  < 19 => MealType.snack,
  _ => MealType.dinner,
};

/// Nutrition values are per [servingSize] [servingUnit].
class Food {
  const Food({
    required this.id,
    required this.name,
    required this.servingSize,
    required this.servingUnit,
    required this.calories,
  });

  final String id;
  final String name;
  final double servingSize;
  final String servingUnit;
  final double calories;
}

class MealItem {
  const MealItem({required this.foodName, required this.quantity});

  final String foodName;

  /// Grams.
  final double quantity;
}

class Meal {
  const Meal({
    required this.id,
    required this.type,
    required this.calories,
    required this.items,
  });

  final String id;
  final MealType type;
  final double calories;
  final List<MealItem> items;
}

/// A food chosen for a meal that is not saved yet.
class DraftItem {
  const DraftItem({required this.food, required this.grams});

  final Food food;
  final double grams;
}
