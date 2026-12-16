import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/decimal.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/core/ui/widgets.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';
import 'package:nutrilens/features/meals/presentation/food_search_bloc.dart';
import 'package:nutrilens/features/meals/presentation/meal_format.dart';

const _gramsRange = (0.1, 5000.0);

/// Pops with the chosen [DraftItem], or nothing.
class FoodSearchScreen extends StatefulWidget {
  const FoodSearchScreen({super.key});

  @override
  State<FoodSearchScreen> createState() => _FoodSearchScreenState();
}

class _FoodSearchScreenState extends State<FoodSearchScreen> {
  late final _bloc = FoodSearchBloc(context.read<MealRepository>())
    ..add(const FoodSearchChanged(''));

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  Future<void> _choose(Food food) async {
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => _GramsDialog(food.name),
    );
    if (amount != null && mounted) {
      Navigator.of(context).pop(DraftItem(food: food, grams: amount));
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return JuicePage(
      background: coral,
      top: Gutter(
        child: Padding(
          padding: EdgeInsets.only(top: padding.top + 8, bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Back',
                  padding: EdgeInsets.zero,
                  alignment: Alignment.centerLeft,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: Navigator.of(context).maybePop,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add food',
                style: TextStyle(
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (text) => _bloc.add(FoodSearchChanged(text)),
                decoration: const InputDecoration(labelText: 'Search foods'),
              ),
            ],
          ),
        ),
      ),
      bottom: WaveEdge(
        color: Colors.white,
        behind: coral,
        child: Gutter(
          child: Padding(
            padding: EdgeInsets.only(top: 16, bottom: 24 + padding.bottom),
            child: BlocBuilder<FoodSearchBloc, FoodSearchState>(
              bloc: _bloc,
              builder: (context, s) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._results(s),
                  const SizedBox(height: 16),
                  const Text(
                    'Food data: USDA FoodData Central',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _results(FoodSearchState s) => switch (s.status) {
    FoodSearchStatus.loading => const [
      Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      ),
    ],
    FoodSearchStatus.failed => [
      const ErrorBanner("Can't search right now. Check your connection."),
      OutlinedButton(
        onPressed: () => _bloc.add(const FoodSearchRetried()),
        child: const Text('Try again'),
      ),
    ],
    FoodSearchStatus.ready when s.foods.isEmpty => const [
      Text(
        'No foods found.',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      SizedBox(height: 4),
      Text('Food names are in English.', style: TextStyle(color: muted)),
    ],
    FoodSearchStatus.ready => [
      for (final food in s.foods) _FoodTile(food, onTap: () => _choose(food)),
    ],
  };
}

class _FoodTile extends StatelessWidget {
  const _FoodTile(this.food, {required this.onTap});

  final Food food;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    food.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${food.calories.round()} kcal per '
                    '${grams(food.servingSize)} ${food.servingUnit}',
                    style: const TextStyle(color: muted, fontSize: 14),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GramsDialog extends StatefulWidget {
  const _GramsDialog(this.name);

  final String name;

  @override
  State<_GramsDialog> createState() => _GramsDialogState();
}

class _GramsDialogState extends State<_GramsDialog> {
  final _form = GlobalKey<FormState>();
  final _grams = TextEditingController();

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  String? _validate(String? text) {
    final value = parseDecimal(text);
    return value != null && value >= _gramsRange.$1 && value <= _gramsRange.$2
        ? null
        : 'Enter grams from 0.1 to 5000.';
  }

  void _submit() {
    if (_form.currentState!.validate()) {
      Navigator.of(context).pop(parseDecimal(_grams.text));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('How many grams?'),
      // The name goes in the scrolling part: a long one must not push the
      // field off a small screen.
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _grams,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validate,
              onFieldSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: 'Grams'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: Navigator.of(context).pop,
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
