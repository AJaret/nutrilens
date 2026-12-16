import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/core/ui/widgets.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_cubit.dart';
import 'package:nutrilens/features/profile/presentation/profile_cubit.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
];

const _heightRange = (100.0, 250.0);
const _weightRange = (30.0, 300.0);

final _decimal = RegExp(r'^\d+(?:[.,]\d+)?$');

/// Digits with an optional comma or dot decimal; anything else (NaN,
/// Infinity, 1e2) is junk.
double? _parse(String? text) {
  final value = (text ?? '').trim();
  return _decimal.hasMatch(value)
      ? double.tryParse(value.replaceFirst(',', '.'))
      : null;
}

String? _validate(
  String? text,
  String label,
  String unit,
  (double, double) range,
) {
  final value = _parse(text);
  if (value == null) {
    return 'Enter your ${label.toLowerCase()} in $unit.';
  }
  if (!(value >= range.$1 && value <= range.$2)) {
    return '$label must be between ${range.$1.toInt()} and '
        '${range.$2.toInt()} $unit.';
  }
  return null;
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.timezone});

  final Future<String> Function() timezone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  late final _cubit = OnboardingCubit(
    context.read<ProfileRepository>(),
    widget.timezone,
  );

  @override
  void dispose() {
    _cubit.close();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  void _continue(OnboardingState s) {
    if (s.step == OnboardingStep.body) {
      if (!_form.currentState!.validate()) return;
      _cubit.setBody(_parse(_height.text)!, _parse(_weight.text)!);
    }
    _cubit.next();
  }

  Future<void> _pickDate(DateTime? current) async {
    final now = DateTime.now();
    final last = DateTime(now.year - 18, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? last,
      firstDate: DateTime(now.year - 120, now.month, now.day),
      lastDate: last,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null && mounted) _cubit.chooseBirthDate(picked);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OnboardingCubit, OnboardingState>(
      bloc: _cubit,
      builder: (context, s) => _page(context, s),
    );
  }

  Widget _page(BuildContext context, OnboardingState s) {
    final padding = MediaQuery.paddingOf(context);
    final steps = s.steps;
    final done = s.step == OnboardingStep.result;
    final index = done ? steps.length : steps.indexOf(s.step);
    final colour = [mango, lilac, coral][index % 3];
    final theme = Theme.of(context);
    final (title, content) = _content(s);
    return PopScope(
      // The first step leaves the app as usual; later ones step back.
      canPop: index == 0 || done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cubit.back();
      },
      child: Theme(
        // Field errors sit on the page colour, so they need dark text on all.
        data: theme.copyWith(
          inputDecorationTheme: theme.inputDecorationTheme.copyWith(
            errorStyle: const TextStyle(
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        child: JuicePage(
          // A new page per step, so each one opens at the top.
          key: ValueKey(s.step),
          background: colour,
          top: Gutter(
            child: Padding(
              padding: EdgeInsets.only(top: padding.top + 8, bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (index > 0 && !done)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back',
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerLeft,
                        icon: const Icon(Icons.arrow_back),
                        onPressed: s.busy ? null : _cubit.back,
                      ),
                    )
                  else if (!done)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: context.read<SessionCubit>().logout,
                        child: const Text('Log out'),
                      ),
                    ),
                  if (!done)
                    Text(
                      'Step ${index + 1} of ${steps.length}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ...content,
                ],
              ),
            ),
          ),
          bottom: WaveEdge(
            color: Colors.white,
            behind: colour,
            child: Gutter(
              child: Padding(
                padding: EdgeInsets.only(top: 16, bottom: 24 + padding.bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.error case final error?) ErrorBanner(error),
                    SubmitButton(
                      label: done ? 'Start' : 'Continue',
                      busy: s.busy,
                      onPressed: done
                          ? () => context.read<ProfileCubit>().onboarded(
                              s.result!,
                            )
                          : s.canContinue
                          ? () => _continue(s)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  (String, List<Widget>) _content(OnboardingState s) => switch (s.step) {
    OnboardingStep.goal => (
      "What's your goal?",
      _options(s.goal, _cubit.chooseGoal, [
        (GoalType.loseFat, 'Lose fat', null),
        (GoalType.maintain, 'Maintain weight', null),
        (GoalType.gainMass, 'Gain muscle', null),
      ]),
    ),
    OnboardingStep.pace => (
      'How fast?',
      _options(s.pace, _cubit.choosePace, [
        (DeficitLevel.light, 'Gentle', 'Easier to stick to, slower results.'),
        (DeficitLevel.medium, 'Steady', 'A good balance for most people.'),
        (
          DeficitLevel.aggressive,
          'Fast',
          'Quicker results, harder to keep up.',
        ),
      ]),
    ),
    OnboardingStep.about => (
      'About you',
      [
        ..._options(s.sex, _cubit.chooseSex, [
          (Sex.female, 'Female', null),
          (Sex.male, 'Male', null),
        ]),
        const SizedBox(height: 8),
        const Text('The calorie formula uses this.'),
        const SizedBox(height: 24),
        _Choice(
          label: 'Birth date',
          selected: s.birthDate != null,
          onTap: () => _pickDate(s.birthDate),
          subtitle: s.birthDate == null
              ? 'Choose a date'
              : '${s.birthDate!.day} ${_months[s.birthDate!.month - 1]} '
                    '${s.birthDate!.year}',
          light: true,
        ),
        const SizedBox(height: 8),
        const Text('You must be 18 or older.'),
      ],
    ),
    OnboardingStep.body => (
      'Your height and weight',
      [
        Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _height,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                validator: (v) => _validate(v, 'Height', 'cm', _heightRange),
                decoration: const InputDecoration(labelText: 'Height (cm)'),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.done,
                validator: (v) => _validate(v, 'Weight', 'kg', _weightRange),
                onFieldSubmitted: (_) => _continue(s),
                decoration: const InputDecoration(labelText: 'Weight (kg)'),
              ),
            ],
          ),
        ),
      ],
    ),
    OnboardingStep.activity => (
      'How active are you?',
      _options(s.activity, _cubit.chooseActivity, [
        (ActivityLevel.sedentary, 'Sedentary', 'Desk job, little exercise.'),
        (ActivityLevel.light, 'Light', 'Exercise 1 to 3 days a week.'),
        (ActivityLevel.moderate, 'Moderate', 'Exercise 3 to 5 days a week.'),
        (ActivityLevel.active, 'Active', 'Hard exercise 6 to 7 days a week.'),
        (
          ActivityLevel.veryActive,
          'Very active',
          'Physical job or training twice a day.',
        ),
      ]),
    ),
    OnboardingStep.result => ('Your daily goal', _result(s.result!)),
  };

  List<Widget> _options<T>(
    T? selected,
    ValueChanged<T> onSelect,
    List<(T, String, String?)> options,
  ) => [
    for (final (value, label, hint) in options) ...[
      _Choice(
        label: label,
        subtitle: hint,
        selected: value == selected,
        onTap: () => onSelect(value),
      ),
      const SizedBox(height: 12),
    ],
  ];

  List<Widget> _result(DailyGoal goal) {
    Widget row(String label, double grams) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            '${grams.round()} g',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
    return [
      Text(
        '${goal.calories.round()} kcal',
        style: const TextStyle(
          fontSize: 56,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: -2,
        ),
      ),
      const SizedBox(height: 24),
      DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Column(
            children: [
              row('Protein', goal.protein),
              row('Carbs', goal.carbs),
              row('Fat', goal.fat),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text('You burn about ${goal.maintenance.round()} kcal a day'),
      const SizedBox(height: 8),
      const Text('This is an estimate, not medical advice.'),
    ];
  }
}

/// A full-width card; a selected one turns ink. One of a mutually exclusive
/// group for screen readers. With [light] it is a plain button that shows
/// [subtitle] as its value.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.light = false,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final dark = selected && !light;
    final fore = dark ? Colors.white : ink;
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: light ? null : true,
      checked: light ? null : selected,
      child: Material(
        color: dark ? ink : Colors.white,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        child: InkWell(
          borderRadius: const BorderRadius.all(Radius.circular(18)),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: light ? muted : fore,
                      fontWeight: FontWeight.w800,
                      fontSize: light ? 13 : 17,
                    ),
                  ),
                  if (subtitle case final text?)
                    Text(
                      text,
                      style: TextStyle(
                        color: dark ? Colors.white : (light ? ink : muted),
                        fontSize: light ? 17 : 14,
                        fontWeight: light ? FontWeight.w700 : null,
                      ),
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
