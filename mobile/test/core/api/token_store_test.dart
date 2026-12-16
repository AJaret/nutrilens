import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/core/api/token_store.dart';

class _BrokenStorage implements FlutterSecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw PlatformException(code: 'keystore unavailable');
}

void main() {
  const tokens = Tokens(access: 'a', refresh: 'r');

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('round-trips tokens and clears them', () async {
    final store = TokenStore();
    expect(await store.read(), isNull);

    await store.write(tokens);
    expect(await store.read(), tokens);

    await store.clear();
    expect(await store.read(), isNull);
  });

  test('treats an unreadable store as signed out', () async {
    final store = TokenStore(_BrokenStorage());

    expect(await store.read(), isNull);
    await store.clear(); // must not throw either
  });
}
