import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/core/ui/widgets.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';
import 'package:nutrilens/features/meals/presentation/food_search_screen.dart';
import 'package:nutrilens/features/meals/presentation/meal_draft_cubit.dart';
import 'package:nutrilens/features/meals/presentation/meal_format.dart';

class AddMealScreen extends StatefulWidget {
  const AddMealScreen({super.key});

  @override
  State<AddMealScreen> createState() => _AddMealScreenState();
}

class _AddMealScreenState extends State<AddMealScreen> {
  late final _cubit = MealDraftCubit(context.read<MealRepository>());

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _addFood() async {
    final item = await Navigator.of(context).push<DraftItem>(
      MaterialPageRoute(builder: (_) => const FoodSearchScreen()),
    );
    if (item != null && mounted) _cubit.add(item);
  }

  Future<void> _save() async {
    if (await _cubit.save() && mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Discard this meal?'),
        content: const Text('The foods you chose will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MealDraftCubit, MealDraftState>(
      bloc: _cubit,
      builder: (context, s) => PopScope(
        // Foods ask first; while saving the screen stays put.
        canPop: !s.busy && s.items.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !s.busy) _confirmLeave();
        },
        child: _page(context, s),
      ),
    );
  }

  Widget _page(BuildContext context, MealDraftState s) {
    final padding = MediaQuery.paddingOf(context);
    return JuicePage(
      background: lilac,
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
                  onPressed: s.busy ? null : Navigator.of(context).maybePop,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Add meal',
                style: TextStyle(
                  fontSize: 32,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in MealType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: s.type == type,
                      onSelected: (_) => _cubit.chooseType(type),
                      showCheckmark: false,
                      backgroundColor: Colors.white,
                      selectedColor: ink,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: s.type == type ? Colors.white : ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottom: WaveEdge(
        color: Colors.white,
        behind: lilac,
        child: Gutter(
          child: Padding(
            padding: EdgeInsets.only(top: 16, bottom: 24 + padding.bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 16),
                    child: Text(
                      'No foods yet.',
                      style: TextStyle(color: muted),
                    ),
                  ),
                for (final (i, item) in s.items.indexed)
                  _ItemRow(item, onRemove: () => _cubit.remove(i)),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: s.canAdd && !s.busy ? _addFood : null,
                  child: const Text('Add food'),
                ),
                const SizedBox(height: 24),
                if (s.error case final error?) ErrorBanner(error),
                SubmitButton(
                  label: 'Save meal',
                  busy: s.busy,
                  onPressed: s.items.isEmpty ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item, {required this.onRemove});

  final DraftItem item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.food.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${grams(item.grams)} g',
                  style: const TextStyle(color: muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove ${item.food.name}',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
