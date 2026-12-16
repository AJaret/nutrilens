import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/token_store.dart';

// Separate file: plain tests start without a binding, like main() before
// WidgetsFlutterBinding.ensureInitialized().
void main() {
  test('reading before Flutter is initialized fails instead of looking signed '
      'out', () async {
    await expectLater(TokenStore().read(), throwsA(isA<FlutterError>()));
  });
}
