import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrilens/features/auth/presentation/auth_form_cubit.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  final loginOk = {
    'login': {'user': userJson(), 'tokens': tokensJson('a1', 'r1')},
  };

  test('a second submit while busy sends one request', () async {
    final gate = Completer<void>();
    final link = FakeLink((_) async {
      await gate.future;
      return ok(loginOk);
    });
    final cubit = AuthFormCubit(Harness(link).repository);

    final first = cubit.login('ada@example.com', 'secret-pass');
    final second = await cubit.login('ada@example.com', 'secret-pass');
    gate.complete();

    expect(second, isFalse);
    expect(await first, isTrue);
    expect(link.requests, hasLength(1));
  });

  test('a failure shows the message and a new submit clears it', () async {
    final link = FakeLink((_) => failure('INVALID_CREDENTIALS'));
    final cubit = AuthFormCubit(Harness(link).repository);

    expect(await cubit.login('a@b.co', 'secret-pass'), isFalse);
    expect(cubit.state.busy, isFalse);
    expect(cubit.state.error, 'Incorrect email or password.');

    final gate = Completer<void>();
    link.handler = (_) async {
      await gate.future;
      return ok(loginOk);
    };
    final retry = cubit.login('a@b.co', 'secret-pass');
    expect(cubit.state.busy, isTrue);
    expect(cubit.state.error, isNull);
    gate.complete();
    expect(await retry, isTrue);
  });

  test('closing while a request is in flight raises nothing', () async {
    final gate = Completer<void>();
    final cubit = AuthFormCubit(
      Harness(
        FakeLink((_) async {
          await gate.future;
          return failure('INVALID_CREDENTIALS');
        }),
      ).repository,
    );

    final result = cubit.register('Grace', 'g@example.com', 'secret-pass');
    await cubit.close();
    gate.complete();

    expect(await result, isFalse);
  });
}
