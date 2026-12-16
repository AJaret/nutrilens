import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';

const _goalFields =
    'goal { maintenanceCalories targetCalories targetProtein targetCarbs targetFat }';

const _profileDocument = 'query Profile { profile { $_goalFields } }';

const _saveDocument =
    '''
mutation SaveProfile(\$input: SaveProfileInput!) {
  saveProfile(input: \$input) { $_goalFields }
}
''';

// The API names enum members in upper snake case: veryActive is VERY_ACTIVE.
String _wire(Enum value) => value.name
    .replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}')
    .toUpperCase();

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class GraphqlProfileRepository implements ProfileRepository {
  GraphqlProfileRepository({required this._api});

  final ApiClient _api;

  @override
  Future<DailyGoal?> dailyGoal() async {
    final data = await _api.send(_profileDocument, authenticated: true);
    final profile = data['profile'] as Map<String, dynamic>?;
    return profile == null ? null : _parse(profile['goal']);
  }

  @override
  Future<DailyGoal> save(ProfileInput input) async {
    final data = await _api.send(
      _saveDocument,
      authenticated: true,
      variables: {
        'input': {
          'birthDate': _date(input.birthDate),
          'sex': _wire(input.sex),
          'heightCm': input.heightCm,
          'weightKg': input.weightKg,
          'activityLevel': _wire(input.activity),
          'goalType': _wire(input.goal),
          'deficitLevel': input.deficit == null ? null : _wire(input.deficit!),
          'timezone': input.timezone,
        },
      },
    );
    return _parse((data['saveProfile'] as Map<String, dynamic>)['goal']);
  }

  DailyGoal _parse(Object? json) {
    final map = json as Map<String, dynamic>;
    double number(String key) => (map[key] as num).toDouble();
    return DailyGoal(
      maintenance: number('maintenanceCalories'),
      calories: number('targetCalories'),
      protein: number('targetProtein'),
      carbs: number('targetCarbs'),
      fat: number('targetFat'),
    );
  }
}
