import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/meals/presentation/add_meal_screen.dart';
import 'package:nutrilens/features/meals/presentation/food_search_screen.dart';

import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/meal_server.dart';
import 'support/meals.dart';

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');
  late MealServer server;

  setUp(() {
    server = MealServer(
      other: (r) => switch (r.operation.operationName) {
        'Login' => ok({
          'login': {
            'user': userJson(name: 'Grace'),
            'tokens': tokensJson('a2', 'r2'),
          },
        }),
        _ => ok(account()),
      },
    );
  });

  Future<Harness> start(
    WidgetTester tester, [
    FutureOr<Response> Function(Request)? handler,
  ]) async {
    usePhone(tester);
    final h = Harness(FakeLink(handler ?? server.call))..store.tokens = saved;
    await tester.pumpWidget(h.app());
    await h.session.restore();
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> addMeal(
    WidgetTester tester, {
    String type = 'Lunch',
    String grams = '200',
  }) async {
    await tester.tap(find.text('Add meal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(type));
    await tester.ensureVisible(find.text('Add food'));
    await tester.tap(find.text('Add food'));
    await tester.pumpAndSettle();
    await chooseFood(tester, 'Egg, boiled', grams);
    await tester.ensureVisible(find.text('Save meal'));
    await tester.tap(find.text('Save meal'));
    await tester.pumpAndSettle();
  }

  testWidgets('an empty day says the glass is empty', (tester) async {
    await start(tester);

    expect(find.text('Your glass is empty'), findsOneWidget);
    expect(find.text('Add meal'), findsOneWidget);
    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);
    expect(find.text('Meal logging is coming soon.'), findsNothing);
  });

  testWidgets('a lost reply is retried with the same id and logs one meal', (
    tester,
  ) async {
    await start(tester);
    server.loseNextSave = true;

    await addMeal(tester);

    expect(find.byType(AddMealScreen), findsOneWidget);
    expect(
      find.text("Can't reach the server. Check your connection and try again."),
      findsOneWidget,
    );
    expect(find.text('Egg, boiled'), findsOneWidget);

    await tester.tap(find.text('Save meal'));
    await tester.pumpAndSettle();

    expect(server.saves, hasLength(2));
    expect(server.saves.first, server.saves.last);
    expect(server.mealsOf('Bearer a1'), hasLength(1));
    expect(find.byType(AddMealScreen), findsNothing);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('310 kcal'), findsOneWidget);
    expect(find.text('Egg, boiled · 200 g'), findsOneWidget);
    expect(find.text('Your glass is empty'), findsNothing);
  });

  testWidgets('discarding after a lost reply still shows the logged meal', (
    tester,
  ) async {
    await start(tester);
    server.loseNextSave = true;
    await addMeal(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(find.byType(AddMealScreen), findsNothing);
    expect(find.text('310 kcal'), findsOneWidget);
  });

  testWidgets('deleting asks first, then removes the meal', (tester) async {
    await start(tester);
    await addMeal(tester);

    await tester.tap(find.byTooltip('Delete lunch'));
    await tester.pumpAndSettle();
    expect(find.text('Delete lunch?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('310 kcal'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete lunch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('310 kcal'), findsNothing);
    expect(find.text('Your glass is empty'), findsOneWidget);
    expect(server.mealsOf('Bearer a1'), isEmpty);
  });

  testWidgets('a failed delete keeps the meal and says so', (tester) async {
    await start(
      tester,
      (r) => r.operation.operationName == 'DeleteMeal'
          ? unreachable()
          : server.call(r),
    );
    await addMeal(tester);

    await tester.tap(find.byTooltip('Delete lunch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('310 kcal'), findsOneWidget);
    expect(
      find.text("Can't reach the server. Check your connection and try again."),
      findsOneWidget,
    );
  });

  testWidgets('a meal already gone on the server just disappears', (
    tester,
  ) async {
    await start(tester);
    await addMeal(tester);
    await tester.tap(find.byTooltip('Delete lunch'));
    await tester.pumpAndSettle();
    server.forget('Bearer a1');
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('310 kcal'), findsNothing);
    expect(find.textContaining('went wrong'), findsNothing);
  });

  testWidgets('loading failure shows a retry and keeps goal and log out', (
    tester,
  ) async {
    var down = true;
    await start(
      tester,
      (r) => down && r.operation.operationName == 'Meals'
          ? unreachable()
          : server.call(r),
    );

    expect(find.text("Can't load today's meals."), findsOneWidget);
    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);

    down = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Your glass is empty'), findsOneWidget);
  });

  testWidgets('returning to the app reloads, quietly even when it fails', (
    tester,
  ) async {
    var down = false;
    await start(
      tester,
      (r) => down && r.operation.operationName == 'Meals'
          ? unreachable()
          : server.call(r),
    );
    await addMeal(tester);

    down = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('310 kcal'), findsOneWidget);
    expect(find.text("Can't load today's meals."), findsNothing);

    down = false;
    server.forget('Bearer a1');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Your glass is empty'), findsOneWidget);
  });

  testWidgets('another account never sees the first one\'s meals', (
    tester,
  ) async {
    final h = await start(tester);
    await addMeal(tester);
    expect(find.text('310 kcal'), findsOneWidget);

    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Email'), 'grace@example.com');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(h.store.tokens!.access, 'a2');
    expect(find.text('Hi, Grace'), findsOneWidget);
    expect(find.text('Your glass is empty'), findsOneWidget);
    expect(find.text('310 kcal'), findsNothing);
  });

  testWidgets('an ended session removes the pushed screens', (tester) async {
    var expired = false;
    await start(
      tester,
      (r) => expired ? failure('UNAUTHENTICATED') : server.call(r),
    );
    await tester.tap(find.text('Add meal'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add food'));
    await tester.tap(find.text('Add food'));
    await tester.pumpAndSettle();
    expect(find.byType(FoodSearchScreen), findsOneWidget);

    expired = true;
    await tester.enterText(find.byType(TextField), 'rice');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.byType(FoodSearchScreen), findsNothing);
    expect(find.byType(AddMealScreen), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}
