import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';
import 'package:nutrilens/features/profile/presentation/profile_cubit.dart';

class _Repository implements ProfileRepository {
  _Repository(this.onGoal);

  Future<DailyGoal?> Function() onGoal;

  @override
  Future<DailyGoal?> dailyGoal() => onGoal();

  @override
  Future<DailyGoal> save(ProfileInput input) => throw UnimplementedError();
}

const _goal = DailyGoal(
  maintenance: 2400,
  calories: 2100,
  protein: 150,
  carbs: 220,
  fat: 70,
);

void main() {
  test('starts loading', () {
    expect(
      ProfileCubit(_Repository(() async => null)).state,
      isA<ProfileLoading>(),
    );
  });

  test('a profile means ready, with its goal', () async {
    final cubit = ProfileCubit(_Repository(() async => _goal));

    await cubit.load();

    expect((cubit.state as ProfileReady).goal, _goal);
  });

  test('no profile yet means missing', () async {
    final cubit = ProfileCubit(_Repository(() async => null));

    await cubit.load();

    expect(cubit.state, isA<ProfileMissing>());
  });

  test('a failure is failed, and retrying recovers', () async {
    var fail = true;
    final cubit = ProfileCubit(
      _Repository(() async {
        if (fail) throw const ApiException(ApiException.network);
        return _goal;
      }),
    );

    await cubit.load();
    expect(cubit.state, isA<ProfileFailed>());

    fail = false;
    final states = <ProfileState>[];
    cubit.stream.listen(states.add);
    await cubit.load();

    expect(states.first, isA<ProfileLoading>());
    expect(cubit.state, isA<ProfileReady>());
  });

  test('onboarded makes the goal ready without asking again', () {
    var asked = 0;
    final cubit = ProfileCubit(
      _Repository(() async {
        asked++;
        return null;
      }),
    );

    cubit.onboarded(_goal);

    expect((cubit.state as ProfileReady).goal, _goal);
    expect(asked, 0);
  });

  test('closing mid-request does not emit afterwards', () async {
    final gate = Completer<DailyGoal?>();
    final cubit = ProfileCubit(_Repository(() => gate.future));

    final loading = cubit.load();
    await cubit.close();
    gate.complete(_goal);

    await expectLater(loading, completes);
  });

  test('closing mid-request does not emit a failure either', () async {
    final gate = Completer<DailyGoal?>();
    final cubit = ProfileCubit(_Repository(() => gate.future));

    final loading = cubit.load();
    await cubit.close();
    gate.completeError(const ApiException(ApiException.network));

    await expectLater(loading, completes);
  });
}
