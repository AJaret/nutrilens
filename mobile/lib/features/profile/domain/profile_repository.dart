import 'package:nutrilens/features/profile/domain/profile.dart';

abstract interface class ProfileRepository {
  /// Null until the user has saved a profile. Failures throw an
  /// `ApiException`.
  Future<DailyGoal?> dailyGoal();

  /// Saves the profile and returns the goal the server calculated for it.
  Future<DailyGoal> save(ProfileInput input);
}
