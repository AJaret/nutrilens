import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:nutrilens/core/api/api_exception.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';

sealed class ProfileState {
  const ProfileState();
}

class ProfileLoading extends ProfileState {
  const ProfileLoading();
}

/// Signed in, but the profile has never been saved.
class ProfileMissing extends ProfileState {
  const ProfileMissing();
}

class ProfileReady extends ProfileState {
  const ProfileReady(this.goal);

  final DailyGoal goal;
}

class ProfileFailed extends ProfileState {
  const ProfileFailed();
}

class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit(this._repository) : super(const ProfileLoading());

  final ProfileRepository _repository;

  Future<void> load() async {
    emit(const ProfileLoading());
    try {
      final goal = await _repository.dailyGoal();
      if (isClosed) return;
      emit(goal == null ? const ProfileMissing() : ProfileReady(goal));
    } on ApiException {
      if (!isClosed) emit(const ProfileFailed());
    }
  }

  void onboarded(DailyGoal goal) => emit(ProfileReady(goal));
}
