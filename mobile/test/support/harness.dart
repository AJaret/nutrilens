import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrilens/features/auth/presentation/session.dart';

import 'fakes.dart';

class Harness {
  Harness(this.link) : store = MemoryTokenStore() {
    session = Session(api: apiClient(link, store), tokens: store);
  }

  final FakeLink link;
  final MemoryTokenStore store;
  late final Session session;
}

Widget inApp(Widget home) => MaterialApp(home: home);

Finder field(String label) => find.widgetWithText(TextFormField, label);

bool obscured(WidgetTester tester, String label) => tester
    .widget<EditableText>(
      find.descendant(of: field(label), matching: find.byType(EditableText)),
    )
    .obscureText;
