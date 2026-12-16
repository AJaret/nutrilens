import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/meals/domain/meal.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';

enum FoodSearchStatus { loading, ready, failed }

class FoodSearchState {
  const FoodSearchState({
    this.status = FoodSearchStatus.loading,
    this.text = '',
    this.foods = const [],
  });

  final FoodSearchStatus status;

  /// The text the foods belong to.
  final String text;
  final List<Food> foods;
}

sealed class FoodSearchEvent {
  const FoodSearchEvent();
}

class FoodSearchChanged extends FoodSearchEvent {
  const FoodSearchChanged(this.text);

  final String text;
}

class FoodSearchRetried extends FoodSearchEvent {
  const FoodSearchRetried();
}

class _FoodSearchRun extends FoodSearchEvent {
  const _FoodSearchRun(this.text);

  final String text;
}

class FoodSearchBloc extends Bloc<FoodSearchEvent, FoodSearchState> {
  FoodSearchBloc(this._repository)
    : super(const FoodSearchState(text: _unset)) {
    on<FoodSearchChanged>(_changed);
    on<FoodSearchRetried>((_, _) => add(_FoodSearchRun(state.text)));
    on<_FoodSearchRun>(_run);
  }

  static const _pause = Duration(milliseconds: 300);
  // Never typed, so the first text always searches, even an empty one.
  static const _unset = '\u0000';

  final MealRepository _repository;
  Timer? _timer;
  int _latest = 0;

  void _changed(FoodSearchChanged event, Emitter<FoodSearchState> emit) {
    final text = event.text.trim();
    _timer?.cancel();
    // Whatever was pending or on its way is now out of date.
    _latest++;
    if (text == state.text && state.status == FoodSearchStatus.ready) return;
    if (text.isEmpty) {
      add(_FoodSearchRun(text));
    } else {
      _timer = Timer(_pause, () => add(_FoodSearchRun(text)));
    }
  }

  Future<void> _run(_FoodSearchRun event, Emitter<FoodSearchState> emit) async {
    final mine = ++_latest;
    emit(FoodSearchState(text: event.text));
    try {
      final foods = await _repository.searchFoods(event.text);
      if (mine != _latest) return;
      emit(
        FoodSearchState(
          status: FoodSearchStatus.ready,
          text: event.text,
          foods: foods,
        ),
      );
    } on ApiException {
      if (mine != _latest) return;
      emit(FoodSearchState(status: FoodSearchStatus.failed, text: event.text));
    }
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
