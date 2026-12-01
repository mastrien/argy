import 'dart:isolate';

import 'package:argy/adapters/package/background_task.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('devolve o resultado da tarefa', () async {
    final value = await runInBackground<int>((_) => 42);

    expect(value, 42);
  });

  test('um isolate que morre sem responder falha em vez de travar', () async {
    await expectLater(
      runInBackground<int>((_) {
        Isolate.current.kill(priority: Isolate.immediate);
        return 1;
      }).timeout(const Duration(seconds: 10)),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('erro de domínio atravessa o isolate com o mesmo tipo', () async {
    await expectLater(
      runInBackground<int>((_) => throw const ArgyInvalidInputError('x')),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });
}
