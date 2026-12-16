import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/ui/error_text.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';
import 'package:uuid/uuid.dart';

class MealDraftState {
  const MealDraftState({
    required this.type,
    this.items = const [],
    this.busy = false,
    this.error,
  });

  final MealType type;
  final List<DraftItem> items;
  final bool busy;
  final String? error;

  bool get canAdd => items.length < maxMealItems;

  /// Any change clears the error.
  MealDraftState copyWith({
    MealType? type,
    List<DraftItem>? items,
    bool? busy,
    String? error,
  }) => MealDraftState(
    type: type ?? this.type,
    items: items ?? this.items,
    busy: busy ?? this.busy,
    error: error,
  );
}

class MealDraftCubit extends Cubit<MealDraftState> {
  MealDraftCubit(this._repository, {DateTime Function()? clock})
    : super(MealDraftState(type: defaultMealType((clock ?? DateTime.now)())));

  final MealRepository _repository;

  // One id per draft: the server treats a repeat as the same meal.
  final String _id = const Uuid().v4();

  void _edit(MealDraftState edited) {
    if (!state.busy) emit(edited);
  }

  void chooseType(MealType type) => _edit(state.copyWith(type: type));

  void add(DraftItem item) {
    if (state.canAdd) _edit(state.copyWith(items: [...state.items, item]));
  }

  void remove(int index) =>
      _edit(state.copyWith(items: [...state.items]..removeAt(index)));

  /// Returns whether the meal was saved; a submit while busy is ignored.
  Future<bool> save() async {
    if (state.busy || state.items.isEmpty) return false;
    emit(state.copyWith(busy: true));
    try {
      await _repository.save(_id, state.type, state.items);
      if (!isClosed) emit(state.copyWith(busy: false));
      return true;
    } catch (e) {
      if (!isClosed) emit(state.copyWith(busy: false, error: errorText(e)));
      return false;
    }
  }
}
