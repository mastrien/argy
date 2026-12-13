import 'dart:async';

import 'package:argy/components/player/playback_controller.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/stats/listening_record.dart';
import 'package:argy/services/listening_time_tracker.dart';
import 'package:argy/services/playback_position_saver.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audio_player.dart';
import '../support/in_memory_library_ports.dart';
import '../support/in_memory_listening_stats.dart';

void main() {
  late InMemoryMediaLibrary library;
  late FakeAudioPlayer player;
  late PlaybackController controller;
  late InMemoryListeningStats stats;
  late ListeningTimeTracker tracker;
  late DateTime now;
  var position = 0;

  setUp(() {
    now = DateTime(2026, 12, 1, 12);
    position = 0;
    library = InMemoryMediaLibrary([
      sampleMediaItem('a', title: 'A', author: 'Autor A'),
      sampleMediaItem('b', title: 'B'),
      sampleMediaItem('p', category: MediaCategory.podcast),
    ]);
    player = FakeAudioPlayer();
    controller = PlaybackController(
      player: player,
      saver: PlaybackPositionSaver(library),
      random: () => 0.5,
    );
    stats = InMemoryListeningStats();
    tracker = ListeningTimeTracker(controller, stats, clock: () => now)
      ..start();
  });

  tearDown(() async {
    await tracker.dispose();
    controller.dispose();
    await player.dispose();
  });

  /// Passa o tempo e entrega uma posição nova, como o player faz.
  Future<void> listen(Duration elapsed) async {
    now = now.add(elapsed);
    player.emitPosition(++position);
    await pumpEventQueue();
  }

  int totalMs([String? mediaId]) => stats.additions
      .where((r) => mediaId == null || r.mediaId == mediaId)
      .fold(0, (sum, r) => sum + r.listenedMs);

  test('o que a faixa carregada ainda deve vai para o id novo', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 1));
    await listen(const Duration(seconds: 3));

    tracker
      ..adoptRenames({'a': 'pc'})
      ..adoptRenames({'pc': 'pc-2'});
    await tracker.flush();

    expect(totalMs('a'), 0);
    expect(totalMs('pc-2'), greaterThan(0));
  });

  test('soma o tempo de relógio enquanto toca e grava ao pausar', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    for (var i = 0; i < 4; i++) {
      await listen(const Duration(seconds: 1));
    }

    await controller.togglePlay();
    await tracker.flush();

    expect(stats.additions, hasLength(1));
    final record = stats.additions.single;
    expect(
      (record.mediaId, record.title, record.author),
      ('a', 'A', 'Autor A'),
    );
    expect(record.provider, MediaSourceProvider.youtube);
    expect(record.day, '2026-12-01');
    expect(record.listenedMs, 4000);
  });

  test(
    'pausado não conta, e ao retomar o intervalo parado é descartado',
    () async {
      await controller.playTracks(library.items, startTrackId: 'a');
      await listen(const Duration(seconds: 2));
      await controller.togglePlay();
      now = now.add(const Duration(minutes: 10));
      await controller.togglePlay();
      await listen(const Duration(seconds: 3));
      await controller.togglePlay();
      await tracker.flush();

      expect(totalMs(), 5000);
    },
  );

  test('relógio que anda para trás não gera tempo negativo', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 3));

    await listen(const Duration(hours: -1));
    await listen(const Duration(seconds: 2));
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs(), 5000);
    expect(stats.additions.every((r) => r.listenedMs > 0), isTrue);
  });

  test('encerrar espera as gravações que ainda estão em andamento', () async {
    final slow = _SlowFirstWrite();
    final slowTracker = ListeningTimeTracker(controller, slow, clock: () => now)
      ..start();
    addTearDown(slowTracker.dispose);
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 2));
    await controller.togglePlay();
    await controller.togglePlay();
    await listen(const Duration(seconds: 3));
    await controller.togglePlay();

    var finished = false;
    final disposing = slowTracker.dispose().then((_) => finished = true);
    await pumpEventQueue();
    expect(finished, isFalse);

    slow.gate.complete();
    await disposing;

    expect(slow.order, [2000, 3000]);
  });

  test('seek não conta: vale o relógio, não a posição', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    now = now.add(const Duration(seconds: 1));
    player.emitPosition(900);
    await pumpEventQueue();
    await listen(const Duration(seconds: 1));
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs(), 2000);
  });

  test('intervalo maior que o limite não é tempo ouvido', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 2));
    await listen(listeningMaxGap + const Duration(seconds: 1));
    await listen(const Duration(seconds: 1));
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs(), 3000);
  });

  test('a velocidade do podcast não infla o total', () async {
    await controller.playTracks(library.items, startTrackId: 'p');
    await controller.setPodcastRate(2);
    for (var i = 0; i < 3; i++) {
      await listen(const Duration(seconds: 1));
      position += 1;
    }
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs('p'), 3000);
    expect(stats.additions.single.category, MediaCategory.podcast);
  });

  test('trocar de faixa grava o tempo de cada uma na sua', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 2));
    await listen(const Duration(seconds: 1));
    await controller.stepNext();
    await listen(const Duration(seconds: 1));
    await listen(const Duration(seconds: 2));
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs('a'), 3000);
    expect(totalMs('b'), 3000);
  });

  test('virar o dia separa o tempo no dia certo', () async {
    now = DateTime(2026, 12, 1, 23, 59, 58);
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 1));
    await listen(const Duration(seconds: 1));
    await listen(const Duration(seconds: 3));
    await controller.togglePlay();
    await tracker.flush();

    // O segundo que atravessa a meia-noite é do dia em que ele começou.
    expect(stats.all.map((r) => (r.day, r.listenedMs)), [
      ('2026-12-01', 2000),
      ('2026-12-02', 3000),
    ]);
  });

  test('grava sozinho a cada 15 s acumulados', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    for (var i = 0; i < 16; i++) {
      await listen(const Duration(seconds: 1));
    }

    expect(totalMs(), greaterThanOrEqualTo(15000));
    await controller.togglePlay();
    await tracker.flush();
    expect(totalMs(), 16000);
  });

  test('o que sobra é gravado ao encerrar o acompanhamento', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 2));
    await listen(const Duration(seconds: 2));

    await tracker.dispose();

    expect(totalMs(), 4000);
  });

  test('falha ao gravar não atrapalha e o tempo seguinte é gravado', () async {
    stats.failsOnWrite = true;
    await controller.playTracks(library.items, startTrackId: 'a');
    await listen(const Duration(seconds: 2));
    await controller.togglePlay();
    await tracker.flush();
    expect(stats.additions, isEmpty);
    expect(controller.errorMessage, isNull);

    stats.failsOnWrite = false;
    await controller.togglePlay();
    await listen(const Duration(seconds: 2));
    await controller.togglePlay();
    await tracker.flush();

    expect(totalMs(), 2000);
  });

  test('sem reprodução nada é gravado', () async {
    await controller.playTracks(library.items, startTrackId: 'a');
    await controller.togglePlay();
    await listen(const Duration(seconds: 3));
    await tracker.flush();

    expect(stats.additions, isEmpty);
  });
}

/// A primeira gravação só termina quando o teste libera.
class _SlowFirstWrite extends InMemoryListeningStats {
  final Completer<void> gate = Completer<void>();
  final List<int> order = [];
  var _calls = 0;

  @override
  Future<void> addListening(ListeningRecord record) async {
    if (_calls++ == 0) await gate.future;
    order.add(record.listenedMs);
    await super.addListening(record);
  }
}
