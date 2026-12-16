import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/meals_cubit.dart';

import '../../../support/meals.dart';

Meal _meal(String id) => Meal(
  id: id,
  type: MealType.lunch,
  calories: 100,
  items: const [MealItem(foodName: 'Egg', quantity: 100)],
);

void main() {
  late FakeMeals meals;

  setUp(() => meals = FakeMeals());

  test('starts loading, then holds today\'s meals', () async {
    meals.onToday = () async => [_meal('a')];
    final cubit = MealsCubit(meals);
    expect(cubit.state.status, MealsStatus.loading);

    await cubit.load();

    expect(cubit.state.status, MealsStatus.ready);
    expect(cubit.state.meals.single.id, 'a');
  });

  test('a first failure is failed, and retrying recovers', () async {
    meals.onToday = () async => throw const ApiException(ApiException.network);
    final cubit = MealsCubit(meals);
    await cubit.load();
    expect(cubit.state.status, MealsStatus.failed);

    meals.onToday = () async => [_meal('a')];
    final states = <MealsStatus>[];
    cubit.stream.listen((s) => states.add(s.status));
    await cubit.load();
    await pumpEventQueue();

    expect(states, [MealsStatus.loading, MealsStatus.ready]);
  });

  test('a reload keeps the list on screen without a spinner', () async {
    meals.onToday = () async => [_meal('a')];
    final cubit = MealsCubit(meals);
    await cubit.load();
    final states = <MealsState>[];
    cubit.stream.listen(states.add);

    meals.onToday = () async => [_meal('a'), _meal('b')];
    await cubit.load();
    await pumpEventQueue();

    expect(states.map((s) => s.status), [MealsStatus.ready]);
    expect(cubit.state.meals.map((m) => m.id), ['a', 'b']);
  });

  test('a failed reload keeps the current list and shows no error', () async {
    meals.onToday = () async => [_meal('a')];
    final cubit = MealsCubit(meals);
    await cubit.load();

    meals.onToday = () async => throw const ApiException(ApiException.network);
    await cubit.load();

    expect(cubit.state.status, MealsStatus.ready);
    expect(cubit.state.meals.single.id, 'a');
    expect(cubit.state.error, isNull);
  });

  test('an older load finishing late does not overwrite a newer one', () async {
    final first = Completer<List<Meal>>();
    final second = Completer<List<Meal>>();
    final answers = [first, second];
    meals.onToday = () => answers.removeAt(0).future;
    final cubit = MealsCubit(meals);

    final older = cubit.load();
    final newer = cubit.load();
    second.complete([_meal('new')]);
    await newer;
    first.complete([_meal('old')]);
    await older;

    expect(cubit.state.meals.single.id, 'new');
  });

  test('an older failure does not replace a newer answer', () async {
    final first = Completer<List<Meal>>();
    final second = Completer<List<Meal>>();
    final answers = [first, second];
    meals.onToday = () => answers.removeAt(0).future;
    final cubit = MealsCubit(meals);

    final older = cubit.load();
    final newer = cubit.load();
    second.complete([_meal('new')]);
    await newer;
    first.completeError(const ApiException(ApiException.network));
    await older;

    expect(cubit.state.status, MealsStatus.ready);
  });

  test('closing while loading emits nothing', () async {
    final answer = Completer<List<Meal>>();
    meals.onToday = () => answer.future;
    final cubit = MealsCubit(meals);
    final loading = cubit.load();

    await cubit.close();
    answer.complete([_meal('a')]);

    await loading;
  });

  group('delete', () {
    late MealsCubit cubit;

    setUp(() async {
      meals.onToday = () async => [_meal('a'), _meal('b')];
      cubit = MealsCubit(meals);
      await cubit.load();
    });

    test('removes the meal and reloads', () async {
      meals.onToday = () async => [_meal('b')];

      await cubit.delete('a');

      expect(meals.deleted, ['a']);
      expect(cubit.state.meals.map((m) => m.id), ['b']);
      expect(cubit.state.deleting, isNull);
    });

    test('is marked while running and ignores a second delete', () async {
      final gate = Completer<void>();
      meals.onDelete = (_) => gate.future;

      final running = cubit.delete('a');
      expect(cubit.state.deleting, 'a');
      await cubit.delete('b');
      gate.complete();
      await running;

      expect(meals.deleted, ['a']);
    });

    test('a failure keeps the meal and shows an error', () async {
      meals.onDelete = (_) async =>
          throw const ApiException(ApiException.network);

      await cubit.delete('a');

      expect(cubit.state.meals.map((m) => m.id), ['a', 'b']);
      expect(cubit.state.deleting, isNull);
      expect(cubit.state.error, isNotNull);
    });

    test('a meal that is already gone counts as deleted', () async {
      meals.onDelete = (_) async => throw const ApiException('NOT_FOUND');
      meals.onToday = () async => [_meal('b')];

      await cubit.delete('a');

      expect(cubit.state.error, isNull);
      expect(cubit.state.meals.map((m) => m.id), ['b']);
    });
  });
}
