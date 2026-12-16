import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/core/ui/error_text.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';

enum OnboardingStep { goal, pace, about, body, activity, result }

class OnboardingState {
  const OnboardingState({
    this.step = OnboardingStep.goal,
    this.goal,
    this.pace,
    this.sex,
    this.birthDate,
    this.heightCm,
    this.weightKg,
    this.activity,
    this.busy = false,
    this.error,
    this.result,
  });

  final OnboardingStep step;
  final GoalType? goal;
  final DeficitLevel? pace;
  final Sex? sex;
  final DateTime? birthDate;
  final double? heightCm;
  final double? weightKg;
  final ActivityLevel? activity;
  final bool busy;
  final String? error;
  final DailyGoal? result;

  /// The questions, in order; pace only applies to fat loss.
  List<OnboardingStep> get steps => [
    OnboardingStep.goal,
    if (goal == GoalType.loseFat) OnboardingStep.pace,
    OnboardingStep.about,
    OnboardingStep.body,
    OnboardingStep.activity,
  ];

  bool get canContinue => switch (step) {
    OnboardingStep.goal => goal != null,
    OnboardingStep.pace => pace != null,
    OnboardingStep.about => sex != null && birthDate != null,
    OnboardingStep.body => true,
    OnboardingStep.activity => activity != null,
    OnboardingStep.result => false,
  };

  /// Any change clears the error.
  OnboardingState copyWith({
    OnboardingStep? step,
    GoalType? goal,
    DeficitLevel? pace,
    bool dropPace = false,
    Sex? sex,
    DateTime? birthDate,
    double? heightCm,
    double? weightKg,
    ActivityLevel? activity,
    bool? busy,
    String? error,
    DailyGoal? result,
  }) => OnboardingState(
    step: step ?? this.step,
    goal: goal ?? this.goal,
    pace: dropPace ? null : pace ?? this.pace,
    sex: sex ?? this.sex,
    birthDate: birthDate ?? this.birthDate,
    heightCm: heightCm ?? this.heightCm,
    weightKg: weightKg ?? this.weightKg,
    activity: activity ?? this.activity,
    busy: busy ?? false,
    error: error,
    result: result ?? this.result,
  );
}

class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit(this._repository, this._timezone)
    : super(const OnboardingState());

  final ProfileRepository _repository;
  final Future<String> Function() _timezone;

  // Ignored while saving: the answers are already on their way.
  void _answer(OnboardingState answered) {
    if (!state.busy) emit(answered);
  }

  // A pace only makes sense for fat loss, and a stale one must not return.
  void chooseGoal(GoalType goal) =>
      _answer(state.copyWith(goal: goal, dropPace: goal != GoalType.loseFat));

  void choosePace(DeficitLevel pace) => _answer(state.copyWith(pace: pace));

  void chooseSex(Sex sex) => _answer(state.copyWith(sex: sex));

  void chooseBirthDate(DateTime date) =>
      _answer(state.copyWith(birthDate: date));

  void setBody(double heightCm, double weightKg) =>
      _answer(state.copyWith(heightCm: heightCm, weightKg: weightKg));

  void chooseActivity(ActivityLevel level) =>
      _answer(state.copyWith(activity: level));

  /// Moves to the next question; after the last one, saves.
  void next() {
    if (state.busy || !state.canContinue) return;
    final steps = state.steps;
    final at = steps.indexOf(state.step);
    if (at == steps.length - 1) {
      _save();
    } else {
      emit(state.copyWith(step: steps[at + 1]));
    }
  }

  void back() {
    final steps = state.steps;
    final at = steps.indexOf(state.step);
    if (state.busy || at <= 0) return;
    emit(state.copyWith(step: steps[at - 1]));
  }

  Future<void> _save() async {
    emit(state.copyWith(busy: true));
    try {
      final goal = state.goal!;
      final result = await _repository.save(
        ProfileInput(
          goal: goal,
          deficit: goal == GoalType.loseFat ? state.pace : null,
          sex: state.sex!,
          birthDate: state.birthDate!,
          heightCm: state.heightCm!,
          weightKg: state.weightKg!,
          activity: state.activity!,
          timezone: await _timezone(),
        ),
      );
      if (isClosed) return;
      emit(state.copyWith(step: OnboardingStep.result, result: result));
    } catch (e) {
      if (isClosed) return;
      final text =
          e is ApiException && e.code == 'BAD_USER_INPUT' && e.message != null
          ? e.message!
          : errorText(e);
      emit(state.copyWith(error: text));
    }
  }
}
