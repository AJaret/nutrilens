import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/features/auth/data/graphql_auth_repository.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/features/meals/data/graphql_meal_repository.dart';
import 'package:nutrilens/features/profile/data/graphql_profile_repository.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_cubit.dart';
import 'package:nutrilens/main.dart';

import 'fakes.dart';

class Harness {
  Harness(this.link) : store = MemoryTokenStore() {
    api = apiClient(link, store);
    repository = GraphqlAuthRepository(api: api, tokens: store);
    profiles = GraphqlProfileRepository(api: api);
    meals = GraphqlMealRepository(api: api);
    session = SessionCubit(repository);
  }

  final FakeLink link;
  final MemoryTokenStore store;
  late final ApiClient api;
  late final GraphqlAuthRepository repository;
  late final GraphqlProfileRepository profiles;
  late final GraphqlMealRepository meals;
  late final SessionCubit session;

  Widget app({Future<String> Function()? timezone}) => NutriLensApp(
    repository: repository,
    profiles: profiles,
    meals: meals,
    session: session,
    timezone: timezone ?? () async => 'Europe/Madrid',
  );

  /// A screen with the repository it reads from the tree.
  Widget inApp(Widget home) => RepositoryProvider<AuthRepository>.value(
    value: repository,
    child: MaterialApp(home: home),
  );
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

bool obscured(WidgetTester tester, String label) => tester
    .widget<EditableText>(
      find.descendant(of: field(label), matching: find.byType(EditableText)),
    )
    .obscureText;

/// May be below the fold on a small screen, so offstage still counts.
Finder continueButton() =>
    find.widgetWithText(FilledButton, 'Continue', skipOffstage: false);

Future<void> tapContinue(WidgetTester tester) async {
  await tester.ensureVisible(continueButton());
  await tester.pumpAndSettle();
  await tester.tap(continueButton());
}

/// Answers one onboarding question and moves on, as a user would.
Future<void> answer(WidgetTester tester, OnboardingStep step) async {
  switch (step) {
    case OnboardingStep.goal:
      await tester.tap(find.text('Lose fat'));
    case OnboardingStep.pace:
      await tester.tap(find.text('Steady'));
    case OnboardingStep.about:
      await tester.tap(find.text('Female'));
      await tester.tap(find.text('Birth date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
    case OnboardingStep.body:
      await tester.enterText(field('Height (cm)'), '170,5');
      await tester.enterText(field('Weight (kg)'), '70');
    case OnboardingStep.activity:
      await tester.tap(find.text('Moderate'));
    case OnboardingStep.result:
      return;
  }
  await tester.pumpAndSettle();
  await tapContinue(tester);
  await tester.pumpAndSettle();
}

/// Answers every question before [target].
Future<void> walkTo(WidgetTester tester, OnboardingStep target) async {
  for (final step in OnboardingStep.values) {
    if (step == target) return;
    await answer(tester, step);
  }
}
