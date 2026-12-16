import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/features/profile/domain/profile.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.goal});

  final DailyGoal goal;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final session = context.watch<SessionCubit>();
    final name = switch (session.state) {
      SessionSignedIn(:final user) => user.name,
      _ => '',
    };
    return JuicePage(
      background: mango,
      top: Padding(
        padding: EdgeInsets.fromLTRB(
          24 + padding.left,
          padding.top + 20,
          24 + padding.right,
          8,
        ),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Hi, $name',
                style: const TextStyle(
                  fontSize: 40,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Daily goal: ${goal.calories.round()} kcal',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const JuiceGlass(),
          ],
        ),
      ),
      bottom: WaveEdge(
        color: Colors.white,
        behind: mango,
        child: Gutter(
          child: Padding(
            padding: EdgeInsets.only(top: 8, bottom: 24 + padding.bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Your glass is empty',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Meal logging is coming soon.',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: session.logout,
                  child: const Text('Log out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
