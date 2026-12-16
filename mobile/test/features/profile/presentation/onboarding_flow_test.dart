import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_cubit.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

void main() {
  const saved = Tokens(access: 'a1', refresh: 'r1');
  Object? profile; // what the profile query answers
  var savedGoal = goalJson(target: 1850);
  Response Function(Request)? saveHandler;
  var loginName = 'Ada';
  late FakeLink link;
  late Harness h;

  var profileDown = false;

  Future<void> pumpApp(
    WidgetTester tester, {
    Tokens? tokens = saved,
    Object? existing,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    profile = existing;
    profileDown = false;
    savedGoal = goalJson(target: 1850);
    saveHandler = null;
    loginName = 'Ada';
    link = FakeLink((r) {
      switch (r.operation.operationName) {
        case 'Me':
          return ok({'me': userJson()});
        case 'Meals':
          return ok({'meals': <Object>[]});
        case 'Profile':
          return profileDown ? unreachable() : ok({'profile': profile});
        case 'SaveProfile':
          return saveHandler?.call(r) ??
              ok({
                'saveProfile': {'goal': savedGoal},
              });
        case 'Login':
          return ok({
            'login': {
              'user': userJson(name: loginName),
              'tokens': tokensJson('a1', 'r1'),
            },
          });
      }
      return ok({});
    });
    h = Harness(link)..store.tokens = tokens;
    await tester.pumpWidget(h.app());
    await h.session.restore();
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> sent() =>
      link.requests.last.variables['input'] as Map<String, dynamic>;

  DateTime eighteenYearsAgo() {
    final now = DateTime.now();
    return DateTime(now.year - 18, now.month, now.day);
  }

  testWidgets('a new user walks from login to the goal and home', (
    tester,
  ) async {
    await pumpApp(tester, tokens: null);
    await tester.enterText(field('Email'), 'ada@example.com');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.text("What's your goal?"), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    await tester.tap(find.text('Lose fat'));
    await tester.pump();
    expect(find.text('Step 1 of 5'), findsOneWidget);
    await tapContinue(tester);
    await tester.pumpAndSettle();

    expect(find.text('How fast?'), findsOneWidget);
    expect(find.text('Step 2 of 5'), findsOneWidget);
    await answer(tester, OnboardingStep.pace);
    await answer(tester, OnboardingStep.about);
    await answer(tester, OnboardingStep.body);
    await answer(tester, OnboardingStep.activity);

    final birth = eighteenYearsAgo();
    final month = birth.month.toString().padLeft(2, '0');
    final day = birth.day.toString().padLeft(2, '0');
    expect(sent(), {
      'birthDate': '${birth.year}-$month-$day',
      'sex': 'FEMALE',
      'heightCm': 170.5,
      'weightKg': 70.0,
      'activityLevel': 'MODERATE',
      'goalType': 'LOSE_FAT',
      'deficitLevel': 'MEDIUM',
      'timezone': 'Europe/Madrid',
    });
    expect(find.text('Your daily goal'), findsOneWidget);
    expect(find.text('1850 kcal'), findsOneWidget);
    expect(find.text('150 g'), findsOneWidget);
    expect(find.text('221 g'), findsOneWidget);
    expect(find.text('70 g'), findsOneWidget);
    expect(find.text('You burn about 2400 kcal a day'), findsOneWidget);
    expect(
      find.text('This is an estimate, not medical advice.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Start'));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(find.text('Daily goal: 1850 kcal'), findsOneWidget);
  });

  testWidgets('a goal without a deficit skips the pace step', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Gain muscle'));
    await tester.pump();
    await tapContinue(tester);
    await tester.pumpAndSettle();

    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('How fast?'), findsNothing);
    await answer(tester, OnboardingStep.about);
    await answer(tester, OnboardingStep.body);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    await tapContinue(tester);
    await tester.pumpAndSettle();

    expect(sent()['goalType'], 'GAIN_MASS');
    expect(sent()['deficitLevel'], isNull);
    expect(sent()['activityLevel'], 'LIGHT');
  });

  testWidgets('continue stays disabled until a choice is made', (tester) async {
    await pumpApp(tester);

    expect(tester.widget<FilledButton>(continueButton()).onPressed, isNull);
    await tester.tap(find.text('Maintain weight'));
    await tester.pump();
    expect(tester.widget<FilledButton>(continueButton()).onPressed, isNotNull);
  });

  testWidgets('options are one exclusive group that reports the choice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester);
    await tester.tap(find.text('Lose fat'));
    await tester.pump();

    expect(
      tester.getSemantics(find.text('Lose fat')),
      isSemantics(
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Maintain weight')),
      isSemantics(
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('back keeps answers, is offered from step 2, and logs out on '
      'step 1', (tester) async {
    await pumpApp(tester);
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('Log out'), findsOneWidget);

    await answer(tester, OnboardingStep.goal);
    await answer(tester, OnboardingStep.pace);
    expect(find.text('Log out'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('How fast?'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text("What's your goal?"), findsOneWidget);
    await tapContinue(tester);
    await tester.pumpAndSettle();
    await tapContinue(tester);
    await tester.pumpAndSettle();
    expect(find.text('Birth date'), findsOneWidget);
  });

  testWidgets('typed height and weight survive going back', (tester) async {
    await pumpApp(tester);
    await walkTo(tester, OnboardingStep.body);
    await tester.enterText(field('Height (cm)'), '172');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tapContinue(tester);
    await tester.pumpAndSettle();

    expect(find.text('172'), findsOneWidget);
  });

  testWidgets('system back goes to the previous step; on the first it leaves', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpApp(tester);
    await answer(tester, OnboardingStep.goal);
    expect(find.text('How fast?'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text("What's your goal?"), findsOneWidget);
    expect(calls, isNot(contains('SystemNavigator.pop')));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls, contains('SystemNavigator.pop'));
  });

  group('height and weight', () {
    Future<void> submit(
      WidgetTester tester,
      String height,
      String weight,
    ) async {
      await tester.enterText(field('Height (cm)'), height);
      await tester.enterText(field('Weight (kg)'), weight);
      await tapContinue(tester);
      await tester.pumpAndSettle();
    }

    for (final bad in [
      '99',
      '251',
      '',
      'abc',
      'NaN',
      'Infinity',
      '1e2',
      '170.',
      '1,7,0',
    ]) {
      testWidgets('height "$bad" is refused under the field', (tester) async {
        await pumpApp(tester);
        await walkTo(tester, OnboardingStep.body);

        await submit(tester, bad, '70');

        expect(
          find.descendant(
            of: find.byType(Form),
            matching: find.textContaining(RegExp(r'between 100 and 250|Enter')),
          ),
          findsOneWidget,
        );
        expect(find.text('How active are you?'), findsNothing);
      });
    }

    for (final bad in ['29', '301', '', 'x', '-70']) {
      testWidgets('weight "$bad" is refused under the field', (tester) async {
        await pumpApp(tester);
        await walkTo(tester, OnboardingStep.body);

        await submit(tester, '170', bad);

        expect(
          find.descendant(
            of: find.byType(Form),
            matching: find.textContaining(RegExp(r'between 30 and 300|Enter')),
          ),
          findsOneWidget,
        );
        expect(find.text('How active are you?'), findsNothing);
      });
    }

    for (final (height, weight, h, w) in [
      ('100', '30', 100.0, 30.0),
      ('250', '300', 250.0, 300.0),
      ('170,5', '70.25', 170.5, 70.25),
      (' 170 ', '70', 170.0, 70.0),
    ]) {
      testWidgets('"$height" and "$weight" are accepted', (tester) async {
        await pumpApp(tester);
        await walkTo(tester, OnboardingStep.body);

        await submit(tester, height, weight);
        expect(find.text('How active are you?'), findsOneWidget);
        await tester.tap(find.text('Sedentary'));
        await tester.pump();
        await tapContinue(tester);
        await tester.pumpAndSettle();

        expect(sent()['heightCm'], h);
        expect(sent()['weightKg'], w);
      });
    }
  });

  testWidgets('the birth date shows unambiguously and the rule is stated', (
    tester,
  ) async {
    await pumpApp(tester);
    await answer(tester, OnboardingStep.goal);
    await answer(tester, OnboardingStep.pace);
    expect(find.text('You must be 18 or older.'), findsOneWidget);
    await tester.tap(find.text('Birth date'));
    await tester.pumpAndSettle();
    expect(find.text('${eighteenYearsAgo().year}'), findsWidgets);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final d = eighteenYearsAgo();
    expect(
      find.text('${d.day} ${_months[d.month - 1]} ${d.year}'),
      findsOneWidget,
    );
  });

  testWidgets('a rejected profile shows the server message and keeps '
      'the answers', (tester) async {
    await pumpApp(tester);
    saveHandler = (_) => Response(
      errors: [
        GraphQLError(
          message: 'A fat loss goal is not allowed below a BMI of 18.5.',
          extensions: {'code': 'BAD_USER_INPUT'},
        ),
      ],
      response: {},
    );
    await walkTo(tester, OnboardingStep.activity);
    await answer(tester, OnboardingStep.activity);

    expect(
      find.text('A fat loss goal is not allowed below a BMI of 18.5.'),
      findsOneWidget,
    );
    expect(find.text('How active are you?'), findsOneWidget);

    saveHandler = null;
    await tapContinue(tester);
    await tester.pumpAndSettle();
    expect(find.text('Your daily goal'), findsOneWidget);
    expect(link.operations.where((o) => o == 'SaveProfile'), hasLength(2));
  });

  testWidgets('an unreadable timezone shows an error and can retry', (
    tester,
  ) async {
    var fail = true;
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    link = FakeLink(
      (r) => switch (r.operation.operationName) {
        'Me' => ok({'me': userJson()}),
        'Profile' => ok({'profile': null}),
        _ => ok({
          'saveProfile': {'goal': goalJson()},
        }),
      },
    );
    h = Harness(link)..store.tokens = saved;
    await tester.pumpWidget(
      h.app(
        timezone: () async {
          if (fail) throw Exception('no zone');
          return 'Europe/Madrid';
        },
      ),
    );
    await h.session.restore();
    await tester.pumpAndSettle();
    await walkTo(tester, OnboardingStep.activity);
    await answer(tester, OnboardingStep.activity);

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(link.operations, isNot(contains('SaveProfile')));

    fail = false;
    await tapContinue(tester);
    await tester.pumpAndSettle();
    expect(find.text('Your daily goal'), findsOneWidget);
  });

  testWidgets('each step opens at the top after a scrolled one', (
    tester,
  ) async {
    await pumpApp(tester);
    await walkTo(tester, OnboardingStep.activity);
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await answer(tester, OnboardingStep.activity);

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(find.text('Your daily goal'), findsOneWidget);
    expect(scroll.position.pixels, 0);
  });

  testWidgets('a returning user goes straight to home', (tester) async {
    await pumpApp(tester, existing: {'goal': goalJson()});

    expect(find.text('Hi, Ada'), findsOneWidget);
    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);
    expect(find.text("What's your goal?"), findsNothing);
  });

  testWidgets('an unreachable profile shows the offline screen and retries', (
    tester,
  ) async {
    await pumpApp(tester, existing: {'goal': goalJson()});
    await h.session.logout();
    await tester.pumpAndSettle();
    profileDown = true;
    h.store.tokens = saved;
    await h.session.restore();
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    profileDown = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);
  });

  testWidgets('another account does not see the former goal', (tester) async {
    await pumpApp(tester, existing: {'goal': goalJson()});
    expect(find.text('Daily goal: 2100 kcal'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    profile = null;
    loginName = 'Grace';
    await tester.enterText(field('Email'), 'grace@example.com');
    await tester.enterText(field('Password'), 'secret-pass');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.text("What's your goal?"), findsOneWidget);
    expect(find.textContaining('Daily goal'), findsNothing);
  });
}
