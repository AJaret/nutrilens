import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/api/api_client.dart';
import 'package:nutrilens/auth/login_screen.dart';
import 'package:nutrilens/auth/register_screen.dart';
import 'package:nutrilens/auth/session.dart';
import 'package:nutrilens/auth/token_store.dart';
import 'package:nutrilens/config.dart';
import 'package:nutrilens/home_screen.dart';

void main() {
  // restore() reads secure storage, which needs the platform channels.
  WidgetsFlutterBinding.ensureInitialized();
  final tokens = TokenStore();
  final session = Session(
    api: ApiClient(link: HttpLink(apiUrl), tokens: tokens),
    tokens: tokens,
  )..restore();
  runApp(NutriLensApp(session: session));
}

class NutriLensApp extends StatelessWidget {
  const NutriLensApp({super.key, required this.session});

  final Session session;

  ThemeData _theme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Colors.green,
      brightness: brightness,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NutriLens',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => switch (session.status) {
          SessionStatus.loading => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          SessionStatus.signedIn => HomeScreen(session: session),
          SessionStatus.offline => _OfflineScreen(onRetry: session.restore),
          SessionStatus.signedOut => _SignedOutFlow(session: session),
        },
      ),
    );
  }
}

class _SignedOutFlow extends StatefulWidget {
  const _SignedOutFlow({required this.session});

  final Session session;

  @override
  State<_SignedOutFlow> createState() => _SignedOutFlowState();
}

class _SignedOutFlowState extends State<_SignedOutFlow> {
  bool _registering = false;

  void _toggle() => setState(() => _registering = !_registering);

  @override
  Widget build(BuildContext context) {
    return _registering
        ? RegisterScreen(session: widget.session, onLogin: _toggle)
        : LoginScreen(session: widget.session, onRegister: _toggle);
  }
}

class _OfflineScreen extends StatelessWidget {
  const _OfflineScreen({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  "Can't reach the server. Your session is saved.",
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
