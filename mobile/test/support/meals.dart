import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';

/// A meal repository whose answers each test sets.
class FakeMeals implements MealRepository {
  Future<List<Food>> Function(String search) onSearch = (_) async => [];
  Future<List<Meal>> Function() onToday = () async => [];
  Future<void> Function(String id, MealType type, List<DraftItem> items)
  onSave = (_, _, _) async {};
  Future<void> Function(String id) onDelete = (_) async {};

  final searches = <String>[];
  final saved = <String>[];
  final deleted = <String>[];

  @override
  Future<List<Food>> searchFoods(String search) {
    searches.add(search);
    return onSearch(search);
  }

  @override
  Future<List<Meal>> today() => onToday();

  @override
  Future<void> save(String id, MealType type, List<DraftItem> items) {
    saved.add(id);
    return onSave(id, type, items);
  }

  @override
  Future<void> delete(String id) {
    deleted.add(id);
    return onDelete(id);
  }
}

const egg = Food(
  id: 'f1',
  name: 'Egg, boiled',
  servingSize: 100,
  servingUnit: 'g',
  calories: 155,
);

const rice = Food(
  id: 'f2',
  name: 'Rice, white, cooked',
  servingSize: 100,
  servingUnit: 'g',
  calories: 130,
);

/// A screen inside the app theme, with the meal repository from the tree.
Widget mealsApp(MealRepository meals, Widget home) =>
    RepositoryProvider<MealRepository>.value(
      value: meals,
      child: MaterialApp(theme: buildTheme(), home: home),
    );

/// On the food search screen: picks [name] and answers the grams question.
Future<void> chooseFood(WidgetTester tester, String name, String grams) async {
  await tester.ensureVisible(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Grams'), grams);
  await tester.tap(find.text('Add'));
  await tester.pumpAndSettle();
}

/// A phone-sized screen. The default test screen is wider than the 448 pixel
/// column, where text wraps differently from what the page measured.
void usePhone(WidgetTester tester, [Size size = const Size(390, 844)]) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
