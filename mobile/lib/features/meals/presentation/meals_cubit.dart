import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/ui/error_text.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';

enum MealsStatus { loading, ready, failed }

class MealsState {
  const MealsState({
    this.status = MealsStatus.loading,
    this.meals = const [],
    this.deleting,
    this.error,
  });

  final MealsStatus status;
  final List<Meal> meals;

  /// The meal being deleted; only one at a time.
  final String? deleting;
  final String? error;

  /// Anything not passed is cleared, except [status] and [meals].
  MealsState copyWith({
    MealsStatus? status,
    List<Meal>? meals,
    String? deleting,
    String? error,
  }) => MealsState(
    status: status ?? this.status,
    meals: meals ?? this.meals,
    deleting: deleting,
    error: error,
  );
}

class MealsCubit extends Cubit<MealsState> {
  MealsCubit(this._repository) : super(const MealsState());

  final MealRepository _repository;
  int _latest = 0;

  /// Shows the spinner only until the first list arrives; later loads (after a
  /// save, or when the app returns) keep the list and ignore failures.
  Future<void> load() async {
    if (isClosed) return;
    final mine = ++_latest;
    if (state.status != MealsStatus.ready) emit(const MealsState());
    try {
      final meals = await _repository.today();
      if (isClosed || mine != _latest) return;
      emit(
        state.copyWith(
          status: MealsStatus.ready,
          meals: meals,
          deleting: state.deleting,
          error: state.error,
        ),
      );
    } on ApiException {
      if (isClosed || mine != _latest) return;
      if (state.status != MealsStatus.ready) {
        emit(const MealsState(status: MealsStatus.failed));
      }
    }
  }

  Future<void> delete(String id) async {
    if (state.deleting != null) return;
    emit(state.copyWith(deleting: id));
    try {
      await _repository.delete(id);
    } on ApiException catch (e) {
      // Already gone is what the user wanted.
      if (e.code != 'NOT_FOUND') {
        if (!isClosed) emit(state.copyWith(error: errorText(e)));
        return;
      }
    }
    if (isClosed) return;
    emit(state.copyWith(meals: [...state.meals.where((m) => m.id != id)]));
    await load();
  }
}
