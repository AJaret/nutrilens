import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/core/api/api_client.dart';
import 'package:nutrilens/features/auth/data/graphql_auth_repository.dart';
import 'package:nutrilens/features/auth/domain/auth_repository.dart';
import 'package:nutrilens/features/auth/presentation/session_cubit.dart';

import 'fakes.dart';

class Harness {
  Harness(this.link) : store = MemoryTokenStore() {
    api = apiClient(link, store);
    repository = GraphqlAuthRepository(api: api, tokens: store);
    session = SessionCubit(repository);
  }

  final FakeLink link;
  final MemoryTokenStore store;
  late final ApiClient api;
  late final GraphqlAuthRepository repository;
  late final SessionCubit session;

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
