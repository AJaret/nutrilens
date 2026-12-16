enum GoalType { loseFat, maintain, gainMass }

enum DeficitLevel { light, medium, aggressive }

enum Sex { female, male }

enum ActivityLevel { sedentary, light, moderate, active, veryActive }

/// Targets calculated by the server; the app never computes them.
class DailyGoal {
  const DailyGoal({
    required this.maintenance,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  final double maintenance;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;
}

class ProfileInput {
  const ProfileInput({
    required this.goal,
    required this.deficit,
    required this.sex,
    required this.birthDate,
    required this.heightCm,
    required this.weightKg,
    required this.activity,
    required this.timezone,
  });

  final GoalType goal;

  /// Only for [GoalType.loseFat].
  final DeficitLevel? deficit;
  final Sex sex;
  final DateTime birthDate;
  final double heightCm;
  final double weightKg;
  final ActivityLevel activity;
  final String timezone;
}
