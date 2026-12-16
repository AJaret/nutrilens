import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/food_search_bloc.dart';

import '../../../support/meals.dart';

Food _food(String name) => Food(
  id: name,
  name: name,
  servingSize: 100,
  servingUnit: 'g',
  calories: 100,
);

const _pause = Duration(milliseconds: 300);

void main() {
  late FakeMeals meals;

  setUp(() => meals = FakeMeals());

  Future<FoodSearchBloc> build(WidgetTester tester) async {
    final bloc = FoodSearchBloc(meals);
    addTearDown(bloc.close);
    return bloc;
  }

  testWidgets('empty text loads the default list right away', (tester) async {
    meals.onSearch = (_) async => [_food('Egg')];
    final bloc = await build(tester);

    bloc.add(const FoodSearchChanged(''));
    await tester.pump();

    expect(meals.searches, ['']);
    expect(bloc.state.status, FoodSearchStatus.ready);
    expect(bloc.state.foods.single.name, 'Egg');
  });

  testWidgets('waits for a pause in typing, then searches once', (
    tester,
  ) async {
    final bloc = await build(tester);

    bloc.add(const FoodSearchChanged('e'));
    await tester.pump(const Duration(milliseconds: 200));
    bloc.add(const FoodSearchChanged('eg'));
    await tester.pump(const Duration(milliseconds: 200));
    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(const Duration(milliseconds: 299));
    expect(meals.searches, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();

    expect(meals.searches, ['egg']);
  });

  testWidgets('a late answer to an older search is ignored', (tester) async {
    final first = Completer<List<Food>>();
    final second = Completer<List<Food>>();
    final answers = [first, second];
    meals.onSearch = (_) => answers.removeAt(0).future;
    final bloc = await build(tester);

    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    bloc.add(const FoodSearchChanged('rice'));
    await tester.pump(_pause);
    second.complete([_food('Rice')]);
    await tester.pump();
    first.complete([_food('Egg')]);
    await tester.pump();

    expect(bloc.state.text, 'rice');
    expect(bloc.state.foods.single.name, 'Rice');
  });

  testWidgets('typing again drops an answer already on its way', (
    tester,
  ) async {
    final first = Completer<List<Food>>();
    meals.onSearch = (_) => first.future;
    final bloc = await build(tester);

    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    bloc.add(const FoodSearchChanged('eggs'));
    await tester.pump();
    first.complete([_food('Egg')]);
    await tester.pump();

    expect(bloc.state.foods, isEmpty);
    await tester.pump(_pause);
  });

  testWidgets('failure shows failed and retry searches the same text', (
    tester,
  ) async {
    meals.onSearch = (_) async =>
        throw const ApiException(ApiException.network);
    final bloc = await build(tester);
    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    await tester.pump();
    expect(bloc.state.status, FoodSearchStatus.failed);

    meals.onSearch = (_) async => [_food('Egg')];
    bloc.add(const FoodSearchRetried());
    await tester.pump();

    expect(meals.searches, ['egg', 'egg']);
    expect(bloc.state.status, FoodSearchStatus.ready);
  });

  testWidgets('the same text does not search again', (tester) async {
    final bloc = await build(tester);
    bloc.add(const FoodSearchChanged(''));
    await tester.pump();

    bloc.add(const FoodSearchChanged(''));
    await tester.pump();
    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    await tester.pump();
    bloc.add(const FoodSearchChanged(' egg '));
    await tester.pump(_pause);
    await tester.pump();

    expect(meals.searches, ['', 'egg']);
  });

  testWidgets('typing back to the shown text cancels the pending search', (
    tester,
  ) async {
    final bloc = await build(tester);
    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    await tester.pump();

    bloc.add(const FoodSearchChanged('eggs'));
    await tester.pump(const Duration(milliseconds: 100));
    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump(_pause);
    await tester.pump();

    expect(meals.searches, ['egg']);
  });

  testWidgets('closing leaves no timer pending', (tester) async {
    final bloc = FoodSearchBloc(meals);

    bloc.add(const FoodSearchChanged('egg'));
    await tester.pump();
    await tester.runAsync(bloc.close);
    // The test fails on exit if a timer is still pending.
  });
}
