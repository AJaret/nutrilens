import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late FakeLink link;
  late Harness h;

  Harness build(Response Function(Request) handler) {
    link = FakeLink(handler);
    return Harness(link)
      ..store.tokens = const Tokens(access: 'a1', refresh: 'r1');
  }

  ProfileInput input({
    GoalType goal = GoalType.loseFat,
    DeficitLevel? deficit = DeficitLevel.medium,
    DateTime? birthDate,
  }) => ProfileInput(
    goal: goal,
    deficit: deficit,
    sex: Sex.female,
    birthDate: birthDate ?? DateTime(1994, 3, 5),
    heightCm: 170.5,
    weightKg: 70,
    activity: ActivityLevel.veryActive,
    timezone: 'Europe/Madrid',
  );

  group('dailyGoal', () {
    test('is null until a profile is saved', () async {
      h = build((_) => ok({'profile': null}));

      expect(await h.profiles.dailyGoal(), isNull);
      expect(link.operations, ['Profile']);
      expect(link.bearerOf(link.requests.single), 'Bearer a1');
    });

    test('parses the five numbers, whole or fractional', () async {
      h = build(
        (_) => ok({
          'profile': {'goal': goalJson()},
        }),
      );

      final goal = (await h.profiles.dailyGoal())!;

      expect(goal.maintenance, 2400.0);
      expect(goal.calories, 2100.0);
      expect(goal.protein, 150.0);
      expect(goal.carbs, 220.5);
      expect(goal.fat, 70.0);
    });
  });

  group('save', () {
    test(
      'sends enum member names, the date as YYYY-MM-DD, and parses',
      () async {
        h = build(
          (_) => ok({
            'saveProfile': {'goal': goalJson(target: 1850.4)},
          }),
        );

        final goal = await h.profiles.save(input());

        expect(goal.calories, 1850.4);
        expect(link.operations, ['SaveProfile']);
        expect(link.bearerOf(link.requests.single), 'Bearer a1');
        expect(link.requests.single.variables['input'], {
          'birthDate': '1994-03-05',
          'sex': 'FEMALE',
          'heightCm': 170.5,
          'weightKg': 70.0,
          'activityLevel': 'VERY_ACTIVE',
          'goalType': 'LOSE_FAT',
          'deficitLevel': 'MEDIUM',
          'timezone': 'Europe/Madrid',
        });
      },
    );

    test('maps the other goals and leaves the deficit null', () async {
      h = build(
        (_) => ok({
          'saveProfile': {'goal': goalJson()},
        }),
      );

      await h.profiles.save(input(goal: GoalType.gainMass, deficit: null));
      await h.profiles.save(input(goal: GoalType.maintain, deficit: null));

      final sent = link.requests.map((r) => r.variables['input'] as Map);
      expect(sent.map((i) => i['goalType']), ['GAIN_MASS', 'MAINTAIN']);
      expect(sent.map((i) => i['deficitLevel']), [null, null]);
    });

    test('a rejected profile keeps the server message and code', () async {
      h = build(
        (_) => Response(
          errors: [
            GraphQLError(
              message: 'A fat loss goal is not allowed below a BMI of 18.5.',
              extensions: {'code': 'BAD_USER_INPUT'},
            ),
          ],
          response: {},
        ),
      );

      await expectLater(
        h.profiles.save(input()),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'BAD_USER_INPUT')
              .having((e) => e.message, 'message', contains('BMI of 18.5')),
        ),
      );
    });
  });
}
