import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/playback/playback_queue.dart';
import 'package:argy/domain/playback/playback_queue_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/in_memory_library_ports.dart';

List<MediaItem> _tracks(int count) => [
  for (var i = 0; i < count; i++) sampleMediaItem('t$i', title: 'Faixa $i'),
];

List<String> _ids(PlaybackQueue queue) => [
  for (final track in queue.orderedTracks) track.id,
];

RandomSource _fixed(List<double> values) {
  var cursor = 0;
  return () => values[cursor++ % values.length];
}

void main() {
  group('startPlaybackQueue', () {
    test('toca uma playlist a partir de qualquer faixa, em ordem natural', () {
      final queue = startPlaybackQueue(tracks: _tracks(4), startTrackId: 't2');

      expect(_ids(queue), ['t0', 't1', 't2', 't3']);
      expect(queue.currentTrack!.id, 't2');
      expect(queue.canStepBackward, isTrue);
      expect(queue.canStepForward, isTrue);
    });

    test(
      'id inicial inexistente começa pela primeira; duplicadas são ignoradas',
      () {
        final tracks = [..._tracks(2), sampleMediaItem('t0')];
        final queue = startPlaybackQueue(tracks: tracks, startTrackId: 'nada');

        expect(_ids(queue), ['t0', 't1']);
        expect(queue.currentTrack!.id, 't0');
      },
    );

    test('lista vazia gera fila vazia sem faixa atual', () {
      final queue = startPlaybackQueue(tracks: const []);

      expect(queue.isEmpty, isTrue);
      expect(queue.currentTrack, isNull);
      expect(queue.canStepForward, isFalse);
      expect(queue.canStepBackward, isFalse);
    });

    test('aleatório desde o início fixa a faixa escolhida em 0', () {
      final queue = startPlaybackQueue(
        tracks: _tracks(5),
        startTrackId: 't3',
        shuffleEnabled: true,
        randomSource: _fixed([0.1, 0.9, 0.5]),
      );

      expect(queue.orderedTracks.first.id, 't3');
      expect(queue.activeOrderPosition, 0);
      expect(_ids(queue).toSet(), {'t0', 't1', 't2', 't3', 't4'});
    });
  });

  group('shuffle', () {
    test('ativar fixa a faixa tocando em 0 e embaralha as demais', () {
      final natural = startPlaybackQueue(
        tracks: _tracks(5),
        startTrackId: 't2',
      );

      final shuffled = toggleShuffle(
        natural,
        true,
        randomSource: _fixed([0.0]),
      );

      expect(shuffled.shuffleEnabled, isTrue);
      expect(shuffled.activeOrderPosition, 0);
      expect(shuffled.currentTrack!.id, 't2');
      expect(_ids(shuffled).toSet(), {'t0', 't1', 't2', 't3', 't4'});
      expect(_ids(shuffled), isNot(['t0', 't1', 't2', 't3', 't4']));
    });

    test('desativar restaura a ordem natural mantendo a faixa atual', () {
      final shuffled = toggleShuffle(
        startPlaybackQueue(tracks: _tracks(5), startTrackId: 't3'),
        true,
        randomSource: _fixed([0.3, 0.7]),
      );
      final advanced = stepQueue(shuffled, QueueDirection.next);
      final playing = advanced.currentTrack!.id;

      final restored = toggleShuffle(advanced, false);

      expect(_ids(restored), ['t0', 't1', 't2', 't3', 't4']);
      expect(restored.currentTrack!.id, playing);
      expect(restored.shuffleEnabled, isFalse);
    });

    test('mesma semente produz a mesma ordem', () {
      List<String> run() => _ids(
        toggleShuffle(
          startPlaybackQueue(tracks: _tracks(6)),
          true,
          randomSource: _fixed([0.2, 0.8, 0.4, 0.6]),
        ),
      );

      expect(run(), run());
    });

    test('fonte aleatória inválida (NaN, fora de 0..1) não quebra', () {
      final queue = toggleShuffle(
        startPlaybackQueue(tracks: _tracks(4)),
        true,
        randomSource: _fixed([double.nan, 7, -3]),
      );

      expect(_ids(queue).toSet(), {'t0', 't1', 't2', 't3'});
    });

    test('fila vazia só guarda a preferência', () {
      expect(toggleShuffle(const PlaybackQueue(), true).shuffleEnabled, isTrue);
    });
  });

  group('step', () {
    test('avança e recua sem passar das pontas', () {
      var queue = startPlaybackQueue(tracks: _tracks(3));

      queue = stepQueue(queue, QueueDirection.previous);
      expect(queue.currentTrack!.id, 't0');
      queue = stepQueue(
        stepQueue(queue, QueueDirection.next),
        QueueDirection.next,
      );
      expect(queue.currentTrack!.id, 't2');
      expect(queue.canStepForward, isFalse);
      queue = stepQueue(queue, QueueDirection.next);
      expect(queue.currentTrack!.id, 't2');
    });
  });

  group('enqueueTrack', () {
    test(
      'tocar em seguida entra logo depois da atual; fim vai para o final',
      () {
        var queue = startPlaybackQueue(tracks: _tracks(3), startTrackId: 't0');

        queue = enqueueTrack(queue, sampleMediaItem('x'), QueuePlacement.next);
        queue = enqueueTrack(queue, sampleMediaItem('y'), QueuePlacement.end);

        expect(_ids(queue), ['t0', 'x', 't1', 't2', 'y']);
        expect(queue.currentTrack!.id, 't0');
      },
    );

    test('faixa já na fila: "em seguida" a move e "fim" não altera', () {
      final base = startPlaybackQueue(tracks: _tracks(4), startTrackId: 't0');

      final moved = enqueueTrack(base, base.tracks[3], QueuePlacement.next);
      final same = enqueueTrack(base, base.tracks[3], QueuePlacement.end);

      expect(_ids(moved), ['t0', 't3', 't1', 't2']);
      expect(moved.currentTrack!.id, 't0');
      expect(_ids(same), _ids(base));
    });

    test('mover a própria faixa atual não muda nada', () {
      final base = startPlaybackQueue(tracks: _tracks(3), startTrackId: 't1');

      final result = enqueueTrack(base, base.tracks[1], QueuePlacement.next);

      expect(_ids(result), _ids(base));
      expect(result.currentTrack!.id, 't1');
    });

    test('fila vazia vira fila de uma faixa', () {
      final queue = enqueueTrack(
        const PlaybackQueue(),
        sampleMediaItem('solo'),
        QueuePlacement.end,
      );

      expect(queue.currentTrack!.id, 'solo');
    });
  });

  group('removeTrackFromQueue', () {
    test('remover outra faixa mantém a atual', () {
      final queue = startPlaybackQueue(tracks: _tracks(4), startTrackId: 't2');

      final next = removeTrackFromQueue(queue, 't0');

      expect(_ids(next), ['t1', 't2', 't3']);
      expect(next.currentTrack!.id, 't2');
    });

    test('remover a faixa atual aponta para a que ocupa o lugar', () {
      final queue = startPlaybackQueue(tracks: _tracks(3), startTrackId: 't1');

      final next = removeTrackFromQueue(queue, 't1');

      expect(_ids(next), ['t0', 't2']);
      expect(next.currentTrack!.id, 't2');
    });

    test('remover a última atual aponta para a nova última', () {
      final queue = startPlaybackQueue(tracks: _tracks(3), startTrackId: 't2');

      expect(removeTrackFromQueue(queue, 't2').currentTrack!.id, 't1');
    });

    test('remover tudo esvazia e id inexistente não altera', () {
      final one = startPlaybackQueue(tracks: _tracks(1));

      expect(removeTrackFromQueue(one, 't0').isEmpty, isTrue);
      expect(removeTrackFromQueue(one, 'nada'), same(one));
    });

    test('em modo aleatório a faixa atual sobrevive à remoção de outra', () {
      final queue = toggleShuffle(
        startPlaybackQueue(tracks: _tracks(5), startTrackId: 't4'),
        true,
        randomSource: _fixed([0.5]),
      );

      final next = removeTrackFromQueue(queue, 't0');

      expect(next.currentTrack!.id, 't4');
      expect(next.shuffleEnabled, isTrue);
      expect(_ids(next), isNot(contains('t0')));
    });
  });

  test('selectQueuedTrack move o ponteiro; id inexistente não altera', () {
    final queue = startPlaybackQueue(tracks: _tracks(3));

    expect(selectQueuedTrack(queue, 't2').currentTrack!.id, 't2');
    expect(selectQueuedTrack(queue, 'nada'), same(queue));
  });

  test('updateTrackInQueue troca os dados da faixa mantendo a posição', () {
    final queue = startPlaybackQueue(tracks: _tracks(2), startTrackId: 't1');
    final updated = sampleMediaItem(
      't1',
      title: 'Novo título',
      category: MediaCategory.podcast,
    );

    final next = updateTrackInQueue(queue, updated);

    expect(next.currentTrack!.title, 'Novo título');
    expect(next.currentTrack!.category, MediaCategory.podcast);
    expect(updateTrackInQueue(queue, sampleMediaItem('zz')), same(queue));
  });
}
