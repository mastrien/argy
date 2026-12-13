import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/sync/peer_serve_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pergunta ao abrir e de tempos em tempos, só com o app na tela', (
    tester,
  ) async {
    var asked = 0;
    final schedule = PeerServeSchedule(() async {
      asked++;
      // Uma falha não encerra o agendamento.
      throw const ArgyNetworkError('fora de casa');
    }, interval: const Duration(seconds: 30));

    schedule
      ..resume()
      ..resume();
    expect(asked, 1);
    await tester.pump(const Duration(seconds: 30));
    expect(asked, 2);

    schedule.pause();
    await tester.pump(const Duration(minutes: 5));
    expect(asked, 2);

    schedule.resume();
    expect(asked, 3);
    schedule.pause();
  });
}
