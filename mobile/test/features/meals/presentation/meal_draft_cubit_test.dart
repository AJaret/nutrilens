import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/meal_draft_cubit.dart';

import '../../../support/meals.dart';

Food _food(String id) => Food(
  id: id,
  name: 'Food $id',
  servingSize: 100,
  servingUnit: 'g',
  calories: 100,
);

DraftItem _item(String id, [double grams = 100]) =>
    DraftItem(food: _food(id), grams: grams);

void main() {
  late FakeMeals meals;

  MealDraftCubit build({DateTime? now}) =>
      MealDraftCubit(meals, clock: () => now ?? DateTime(2026, 1, 1, 13));

  setUp(() => meals = FakeMeals());

  test('the type starts from the local hour', () {
    expect(build(now: DateTime(2026, 1, 1, 8)).state.type, MealType.breakfast);
    expect(build().state.type, MealType.lunch);
    expect(build(now: DateTime(2026, 1, 1, 21)).state.type, MealType.dinner);
  });

  test('adds, removes and keeps the chosen type', () {
    final cubit = build()
      ..chooseType(MealType.snack)
      ..add(_item('a'))
      ..add(_item('b'))
      ..remove(0);

    expect(cubit.state.type, MealType.snack);
    expect(cubit.state.items.map((i) => i.food.id), ['b']);
  });

  test('stops at 30 foods', () {
    final cubit = build();
    for (var i = 0; i < 31; i++) {
      cubit.add(_item('$i'));
    }

    expect(cubit.state.items, hasLength(30));
    expect(cubit.state.canAdd, isFalse);
  });

  test('saving without foods does nothing', () async {
    final cubit = build();

    expect(await cubit.save(), isFalse);
    expect(meals.saved, isEmpty);
  });

  test('a failed save keeps everything and a retry reuses the id', () async {
    final cubit = build()
      ..chooseType(MealType.dinner)
      ..add(_item('a', 150));
    meals.onSave = (_, _, _) async =>
        throw const ApiException(ApiException.network);

    expect(await cubit.save(), isFalse);
    expect(cubit.state.error, isNotNull);
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.type, MealType.dinner);
    expect(cubit.state.items.single.grams, 150);

    meals.onSave = (_, _, _) async {};
    expect(await cubit.save(), isTrue);
    expect(meals.saved, hasLength(2));
    expect(meals.saved.first, meals.saved.last);
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
        r'[0-9a-f]{12}$',
      ).hasMatch(meals.saved.first),
      isTrue,
    );
  });

  test('another draft gets another id', () async {
    final first = build()..add(_item('a'));
    final second = build()..add(_item('a'));
    await first.save();
    await second.save();

    expect(meals.saved.first, isNot(meals.saved.last));
  });

  test('edits and a second submit are ignored while saving', () async {
    final gate = Completer<void>();
    meals.onSave = (_, _, _) => gate.future;
    final cubit = build()..add(_item('a'));

    final saving = cubit.save();
    expect(cubit.state.busy, isTrue);
    cubit
      ..add(_item('b'))
      ..remove(0)
      ..chooseType(MealType.snack);
    expect(await cubit.save(), isFalse);
    gate.complete();
    expect(await saving, isTrue);

    expect(meals.saved, hasLength(1));
    expect(cubit.state.items.single.food.id, 'a');
    expect(cubit.state.type, MealType.lunch);
  });

  test('closing while saving emits nothing', () async {
    final gate = Completer<void>();
    meals.onSave = (_, _, _) => gate.future;
    final cubit = build()..add(_item('a'));
    final saving = cubit.save();

    await cubit.close();
    gate.completeError(const ApiException(ApiException.network));

    expect(await saving, isFalse);
  });

  test('an edit clears the error', () async {
    meals.onSave = (_, _, _) async => throw const ApiException('X');
    final cubit = build()..add(_item('a'));
    await cubit.save();

    cubit.add(_item('b'));

    expect(cubit.state.error, isNull);
  });
}
