import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/core/api/token_store.dart';
import 'package:nutrilens/core/config.dart';
import 'package:nutrilens/core/ui/juice.dart';
import 'package:nutrilens/core/ui/theme.dart';
import 'package:nutrilens/features/auth/data/graphql_auth_repository.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/presentation/login_screen.dart';
import 'package:nutrilens/features/auth/presentation/register_screen.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';
import 'package:nutrilens/features/home/presentation/home_screen.dart';
import 'package:nutrilens/features/meals/data/graphql_meal_repository.dart';
import 'package:nutrilens/features/meals/domain/meal_repository.dart';
import 'package:nutrilens/features/meals/presentation/meals_cubit.dart';
import 'package:nutrilens/features/profile/data/graphql_profile_repository.dart';
import 'package:nutrilens/features/profile/domain/profile_repository.dart';
import 'package:nutrilens/features/profile/presentation/onboarding_screen.dart';
import 'package:nutrilens/features/profile/presentation/profile_cubit.dart';

void main() {
  // restore() reads secure storage, which needs the platform channels.
  WidgetsFlutterBinding.ensureInitialized();
  // Lets the page colours reach under the system bars on Android.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final tokens = TokenStore();
  final api = ApiClient(link: HttpLink(apiUrl), tokens: tokens);
  final repository = GraphqlAuthRepository(api: api, tokens: tokens);
  runApp(
    NutriLensApp(
      repository: repository,
      profiles: GraphqlProfileRepository(api: api),
      meals: GraphqlMealRepository(api: api),
      session: SessionCubit(repository)..restore(),
    ),
  );
}

Future<String> _deviceTimezone() async =>
    (await FlutterTimezone.getLocalTimezone()).identifier;

class NutriLensApp extends StatefulWidget {
  const NutriLensApp({
    super.key,
    required this.repository,
    required this.profiles,
    required this.meals,
    required this.session,
    this.timezone = _deviceTimezone,
  });

  final AuthRepository repository;
  final ProfileRepository profiles;
  final MealRepository meals;
  final SessionCubit session;
  final Future<String> Function() timezone;

  @override
  State<NutriLensApp> createState() => _NutriLensAppState();
}

class _NutriLensAppState extends State<NutriLensApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final timezone = widget.timezone;
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<AuthRepository>.value(value: widget.repository),
        RepositoryProvider<ProfileRepository>.value(value: widget.profiles),
        RepositoryProvider<MealRepository>.value(value: widget.meals),
      ],
      child: BlocProvider<SessionCubit>.value(
        value: widget.session,
        // Screens pushed above home would otherwise stay over the login.
        child: BlocListener<SessionCubit, SessionState>(
          listenWhen: (_, state) => state is SessionSignedOut,
          listener: (_, _) =>
              _navigator.currentState?.popUntil((route) => route.isFirst),
          child: MaterialApp(
            navigatorKey: _navigator,
            title: 'NutriLens',
            theme: buildTheme(),
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: systemOverlay,
              child: child!,
            ),
            home: BlocBuilder<SessionCubit, SessionState>(
              builder: (context, state) => switch (state) {
                SessionLoading() => const _Loading(),
                SessionSignedIn() => _SignedIn(timezone: timezone),
                SessionOffline() => _OfflineScreen(
                  onRetry: context.read<SessionCubit>().restore,
                ),
                SessionSignedOut() => const _SignedOutFlow(),
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Signed in: the profile decides between onboarding and home. It lives here
/// so another account starts with a fresh one.
class _SignedIn extends StatelessWidget {
  const _SignedIn({required this.timezone});

  final Future<String> Function() timezone;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          ProfileCubit(context.read<ProfileRepository>())..load(),
      child: BlocBuilder<ProfileCubit, ProfileState>(
        builder: (context, state) => switch (state) {
          ProfileLoading() => const _Loading(),
          ProfileMissing() => OnboardingScreen(timezone: timezone),
          ProfileReady(:final goal) => BlocProvider(
            // Only once the profile exists, and per account.
            create: (context) =>
                MealsCubit(context.read<MealRepository>())..load(),
            child: HomeScreen(goal: goal),
          ),
          ProfileFailed() => _OfflineScreen(
            onRetry: context.read<ProfileCubit>().load,
          ),
        },
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: coral,
    body: Center(child: CircularProgressIndicator()),
  );
}

class _SignedOutFlow extends StatefulWidget {
  const _SignedOutFlow();

  @override
  State<_SignedOutFlow> createState() => _SignedOutFlowState();
}

class _SignedOutFlowState extends State<_SignedOutFlow> {
  bool _registering = false;

  void _toggle() => setState(() => _registering = !_registering);

  @override
  Widget build(BuildContext context) {
    return _registering
        ? RegisterScreen(onLogin: _toggle)
        : LoginScreen(onRegister: _toggle);
  }
}

class _OfflineScreen extends StatelessWidget {
  const _OfflineScreen({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return JuicePage(
      background: mango,
      top: Padding(
        padding: EdgeInsets.fromLTRB(
          24 + padding.left,
          padding.top + 140,
          24 + padding.right,
          24,
        ),
        child: const Text(
          "Can't reach the server. Your session is saved.",
          style: TextStyle(
            fontSize: 28,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
        ),
      ),
      bottom: WaveEdge(
        color: Colors.white,
        behind: mango,
        child: Gutter(
          child: Padding(
            padding: EdgeInsets.only(top: 16, bottom: 24 + padding.bottom),
            child: FilledButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ),
      ),
    );
  }
}
