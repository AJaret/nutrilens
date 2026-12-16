import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/core/ui/widgets.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/presentation/add_meal_screen.dart';
import 'package:nutrilens/features/meals/presentation/meal_format.dart';
import 'package:nutrilens/features/meals/presentation/meals_cubit.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.goal});

  final DailyGoal goal;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The day may have changed while the app was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<MealsCubit>().load();
  }

  Future<void> _addMeal() async {
    final meals = context.read<MealsCubit>();
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AddMealScreen()));
    // Even after a discard: a save whose reply was lost did reach the server.
    await meals.load();
  }

  Future<void> _confirmDelete(Meal meal) async {
    final cubit = context.read<MealsCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Delete ${meal.type.name}?'),
        content: const Text('This removes it from today.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await cubit.delete(meal.id);
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final session = context.watch<SessionCubit>();
    final name = switch (session.state) {
      SessionSignedIn(:final user) => user.name,
      _ => '',
    };
    return JuicePage(
      background: mango,
      top: Padding(
        padding: EdgeInsets.fromLTRB(
          24 + padding.left,
          padding.top + 20,
          24 + padding.right,
          8,
        ),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Hi, $name',
                style: const TextStyle(
                  fontSize: 40,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Daily goal: ${widget.goal.calories.round()} kcal',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const JuiceGlass(),
          ],
        ),
      ),
      bottom: WaveEdge(
        color: Colors.white,
        behind: mango,
        child: Gutter(
          child: Padding(
            padding: EdgeInsets.only(top: 8, bottom: 24 + padding.bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BlocBuilder<MealsCubit, MealsState>(
                  builder: (context, s) => _meals(context, s),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _addMeal,
                  child: const Text('Add meal'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: session.logout,
                  child: const Text('Log out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _meals(BuildContext context, MealsState s) {
    return switch (s.status) {
      MealsStatus.loading => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
      MealsStatus.failed => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Can't load today's meals.",
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: context.read<MealsCubit>().load,
            child: const Text('Try again'),
          ),
        ],
      ),
      MealsStatus.ready when s.meals.isEmpty => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your glass is empty',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          SizedBox(height: 4),
          Text('Add your first meal.', style: TextStyle(color: muted)),
        ],
      ),
      MealsStatus.ready => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.error case final error?) ErrorBanner(error),
          for (final meal in s.meals)
            _MealEntry(
              meal,
              onDelete: s.deleting == null ? () => _confirmDelete(meal) : null,
            ),
        ],
      ),
    };
  }
}

class _MealEntry extends StatelessWidget {
  const _MealEntry(this.meal, {required this.onDelete});

  final Meal meal;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: ink, width: 2),
          borderRadius: const BorderRadius.all(Radius.circular(18)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meal.type.label,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${meal.calories.round()} kcal',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      for (final item in meal.items)
                        Text(
                          '${item.foodName} · ${grams(item.quantity)} g',
                          style: const TextStyle(color: muted),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete ${meal.type.name}',
                icon: const Icon(Icons.delete_outline),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
