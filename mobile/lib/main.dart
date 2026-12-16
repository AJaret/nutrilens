import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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

void main() {
  // restore() reads secure storage, which needs the platform channels.
  WidgetsFlutterBinding.ensureInitialized();
  // Lets the page colours reach under the system bars on Android.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final tokens = TokenStore();
  final repository = GraphqlAuthRepository(
    api: ApiClient(link: HttpLink(apiUrl), tokens: tokens),
    tokens: tokens,
  );
  runApp(
    NutriLensApp(
      repository: repository,
      session: SessionCubit(repository)..restore(),
    ),
  );
}

class NutriLensApp extends StatelessWidget {
  const NutriLensApp({
    super.key,
    required this.repository,
    required this.session,
  });

  final AuthRepository repository;
  final SessionCubit session;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<AuthRepository>.value(
      value: repository,
      child: BlocProvider<SessionCubit>.value(
        value: session,
        child: MaterialApp(
          title: 'NutriLens',
          theme: buildTheme(),
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: systemOverlay,
            child: child!,
          ),
          home: BlocBuilder<SessionCubit, SessionState>(
            builder: (context, state) => switch (state) {
              SessionLoading() => const Scaffold(
                backgroundColor: coral,
                body: Center(child: CircularProgressIndicator()),
              ),
              SessionSignedIn() => const HomeScreen(),
              SessionOffline() => _OfflineScreen(
                onRetry: context.read<SessionCubit>().restore,
              ),
              SessionSignedOut() => const _SignedOutFlow(),
            },
          ),
        ),
      ),
    );
  }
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
