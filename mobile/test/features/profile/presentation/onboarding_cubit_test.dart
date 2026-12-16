import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_cubit.dart';

const _goal = DailyGoal(
  maintenance: 2400,
  calories: 2100,
  protein: 150,
  carbs: 220,
  fat: 70,
);

class _Repository implements ProfileRepository {
  Future<DailyGoal> Function(ProfileInput) onSave = (_) async => _goal;
  final saved = <ProfileInput>[];

  @override
  Future<DailyGoal?> dailyGoal() async => null;

  @override
  Future<DailyGoal> save(ProfileInput input) {
    saved.add(input);
    return onSave(input);
  }
}

void main() {
  late _Repository repository;
  late OnboardingCubit cubit;
  var timezone = () async => 'Europe/Madrid';

  setUp(() {
    repository = _Repository();
    timezone = () async => 'Europe/Madrid';
    cubit = OnboardingCubit(repository, () => timezone());
  });

  void answerAll({GoalType goal = GoalType.maintain}) {
    cubit.chooseGoal(goal);
    if (goal == GoalType.loseFat) {
      cubit.next();
      cubit.choosePace(DeficitLevel.light);
    }
    cubit.next();
    cubit.chooseSex(Sex.male);
    cubit.chooseBirthDate(DateTime(1990, 1, 31));
    cubit.next();
    cubit.setBody(180, 80);
    cubit.next();
    cubit.chooseActivity(ActivityLevel.active);
  }

  group('steps', () {
    test('start at the goal and cannot continue without a choice', () {
      expect(cubit.state.step, OnboardingStep.goal);
      expect(cubit.state.canContinue, isFalse);
      cubit.next();
      expect(cubit.state.step, OnboardingStep.goal);
    });

    test('fat loss adds the pace step: five steps', () {
      cubit.chooseGoal(GoalType.loseFat);

      expect(cubit.state.steps, [
        OnboardingStep.goal,
        OnboardingStep.pace,
        OnboardingStep.about,
        OnboardingStep.body,
        OnboardingStep.activity,
      ]);
      cubit.next();
      expect(cubit.state.step, OnboardingStep.pace);
      expect(cubit.state.canContinue, isFalse);
      cubit.choosePace(DeficitLevel.medium);
      cubit.next();
      expect(cubit.state.step, OnboardingStep.about);
    });

    test('other goals skip pace: four steps', () {
      cubit.chooseGoal(GoalType.gainMass);
      cubit.next();

      expect(cubit.state.steps, hasLength(4));
      expect(cubit.state.step, OnboardingStep.about);
    });

    test('about needs both sex and birth date', () {
      cubit.chooseGoal(GoalType.maintain);
      cubit.next();
      cubit.chooseSex(Sex.female);
      expect(cubit.state.canContinue, isFalse);
      cubit.chooseBirthDate(DateTime(1990, 1, 31));
      expect(cubit.state.canContinue, isTrue);
    });

    test('back keeps every answer', () {
      answerAll(goal: GoalType.loseFat);
      cubit.back();
      cubit.back();
      cubit.back();

      expect(cubit.state.step, OnboardingStep.pace);
      expect(cubit.state.pace, DeficitLevel.light);
      expect(cubit.state.sex, Sex.male);
      expect(cubit.state.birthDate, DateTime(1990, 1, 31));
      expect(cubit.state.heightCm, 180);
      expect(cubit.state.weightKg, 80);
      expect(cubit.state.activity, ActivityLevel.active);
    });

    test('back on the first step stays put', () {
      cubit.back();

      expect(cubit.state.step, OnboardingStep.goal);
    });

    test('changing away from fat loss drops the pace and its step', () async {
      answerAll(goal: GoalType.loseFat);
      cubit.back();
      cubit.back();
      cubit.back();
      cubit.back();
      cubit.chooseGoal(GoalType.gainMass);

      expect(cubit.state.pace, isNull);
      expect(cubit.state.steps, isNot(contains(OnboardingStep.pace)));

      cubit.next();
      cubit.next();
      cubit.next();
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(repository.saved.single.deficit, isNull);
    });

    test('choosing fat loss again does not bring the old pace back', () {
      cubit.chooseGoal(GoalType.loseFat);
      cubit.choosePace(DeficitLevel.aggressive);
      cubit.chooseGoal(GoalType.maintain);
      cubit.chooseGoal(GoalType.loseFat);

      expect(cubit.state.pace, isNull);
    });
  });

  group('submit', () {
    test(
      'saves the answers, the device timezone, then shows the goal',
      () async {
        answerAll(goal: GoalType.loseFat);
        cubit.next();
        await Future<void>.delayed(Duration.zero);

        final saved = repository.saved.single;
        expect(saved.goal, GoalType.loseFat);
        expect(saved.deficit, DeficitLevel.light);
        expect(saved.timezone, 'Europe/Madrid');
        expect(saved.heightCm, 180);
        expect(cubit.state.step, OnboardingStep.result);
        expect(cubit.state.result, _goal);
        expect(cubit.state.busy, isFalse);
      },
    );

    test('a second submit while busy is ignored', () async {
      final gate = Completer<DailyGoal>();
      repository.onSave = (_) => gate.future;
      answerAll();

      cubit.next();
      cubit.next();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.busy, isTrue);
      expect(repository.saved, hasLength(1));
      gate.complete(_goal);
    });

    test('changing an answer while saving is ignored', () async {
      final gate = Completer<DailyGoal>();
      repository.onSave = (_) => gate.future;
      answerAll();
      cubit.next();
      await Future<void>.delayed(Duration.zero);

      cubit.chooseActivity(ActivityLevel.light);
      cubit.next();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.busy, isTrue);
      expect(cubit.state.activity, ActivityLevel.active);
      expect(repository.saved, hasLength(1));
      gate.complete(_goal);
    });

    test('a failure keeps every answer and a retry can succeed', () async {
      var fail = true;
      repository.onSave = (_) async {
        if (fail) throw const ApiException(ApiException.network);
        return _goal;
      };
      answerAll();

      cubit.next();
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.step, OnboardingStep.activity);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.error, contains("Can't reach the server"));
      expect(cubit.state.activity, ActivityLevel.active);
      expect(cubit.state.heightCm, 180);

      fail = false;
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.result, _goal);
      expect(cubit.state.error, isNull);
    });

    test('changing an answer clears the error', () async {
      repository.onSave = (_) async => throw const ApiException('X');
      answerAll();
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.error, isNotNull);

      cubit.chooseActivity(ActivityLevel.light);

      expect(cubit.state.error, isNull);
    });

    test('shows the server message only for BAD_USER_INPUT', () async {
      answerAll();
      repository.onSave = (_) async => throw const ApiException(
        'BAD_USER_INPUT',
        message: 'A fat loss goal is not allowed below a BMI of 18.5.',
      );
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(
        cubit.state.error,
        'A fat loss goal is not allowed below a BMI of 18.5.',
      );

      repository.onSave = (_) async => throw const ApiException(
        'INTERNAL_SERVER_ERROR',
        message: 'db password is hunter2',
      );
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.error, 'Something went wrong. Please try again.');

      repository.onSave = (_) async =>
          throw const ApiException('BAD_USER_INPUT');
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.error, 'Please check the details you entered.');
    });

    test('an unreadable timezone is an error and nothing is sent', () async {
      timezone = () async => throw Exception('no zone');
      answerAll();

      cubit.next();
      await Future<void>.delayed(Duration.zero);

      expect(repository.saved, isEmpty);
      expect(cubit.state.busy, isFalse);
      expect(cubit.state.error, 'Something went wrong. Please try again.');

      timezone = () async => 'America/Lima';
      cubit.next();
      await Future<void>.delayed(Duration.zero);
      expect(repository.saved.single.timezone, 'America/Lima');
    });

    test('closing mid-request does not emit afterwards', () async {
      final gate = Completer<DailyGoal>();
      repository.onSave = (_) => gate.future;
      answerAll();

      cubit.next();
      await Future<void>.delayed(Duration.zero);
      await cubit.close();
      gate.complete(_goal);

      await Future<void>.delayed(Duration.zero);
    });
  });
}
