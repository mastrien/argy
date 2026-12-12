import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/sync/sync_library.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

/// Os ajustes feitos pelo usuário na faixa `y`.
final SyncTrack _tuned = track(
  'y',
  url: 'u',
  title: 'Meu nome',
  author: 'Minha banda',
  category: MediaCategory.podcast,
  manual: true,
  start: 30,
  end: 90,
  position: 50,
);

final SyncTrack _other = track('k');

final SyncLibrary _base = library(
  [_tuned, _other],
  [
    list('p', ['y', 'k']),
  ],
);

/// Um aparelho que apagou `y` e baixou a mesma URL: id novo, valores padrão,
/// fora da playlist (a cascata tirou o registro antigo).
SyncLibrary _redownloaded(String id) => library(
  [track(id, url: 'u'), _other],
  [
    list('p', ['k']),
  ],
);

void _expectKept(SyncRound round, String id, List<String> order) {
  for (final side in [round.phone, round.pc]) {
    final found = side.tracks.firstWhere((item) => item.id == id);
    expect(found.editable, _tuned.editable);
    expect(side.playlists.single.trackIds, order);
  }
  final again = synchronize(round.plan.nextBase, round.phone, round.pc).plan;
  expect(again.phone.isEmpty && again.pc.isEmpty, isTrue);
}

void main() {
  test('baixar de novo no celular não apaga os ajustes do PC', () {
    final round = synchronize(_base, _redownloaded('z'), _base);

    expect(round.plan.renames, {'z': 'y'});
    _expectKept(round, 'y', ['y', 'k']);
  });

  test('baixar de novo no PC não apaga os ajustes do celular', () {
    final round = synchronize(_base, _base, _redownloaded('w'));

    expect(round.plan.renames, {'y': 'w'});
    _expectKept(round, 'w', ['w', 'k']);
  });

  test('baixada de novo no PC, a ordem mudada no celular se mantém', () {
    final reordered = library(
      [_tuned, _other],
      [
        list('p', ['k', 'y']),
      ],
    );

    final round = synchronize(_base, reordered, _redownloaded('w'));

    _expectKept(round, 'w', ['k', 'w']);
  });

  test('baixada de novo no PC, o que o celular tirou continua fora', () {
    final removed = library(
      [_tuned, _other],
      [
        list('p', ['k']),
      ],
    );

    final round = synchronize(_base, removed, _redownloaded('w'));

    expect(round.pc.playlists.single.trackIds, ['k']);
  });

  test('o que o PC fez depois de baixar de novo não se perde', () {
    final base = library([track('y', url: 'u', position: 50, playedAt: 100)]);
    final used = library([
      track(
        'w',
        url: 'u',
        category: MediaCategory.podcast,
        manual: true,
        start: 15,
        end: 80,
        position: 2400,
        playedAt: 900,
      ),
    ]);

    for (final phone in [
      base,
      library([
        track('y', url: 'u', position: 50, playedAt: 100, audio: false),
      ]),
    ]) {
      final merged = synchronize(base, phone, used).phone.tracks.single;
      // Tudo o que se fez no PC, com o título que o celular já tinha.
      final expected = used.tracks.single.copyWith(title: 'Faixa y');
      expect(merged.editable, expected.editable);
    }
  });

  test('a lista mudada no PC mantém o lugar da faixa baixada de novo', () {
    final added = library(
      [track('w', url: 'u'), _other, track('m')],
      [
        list('p', ['k', 'm']),
      ],
    );

    final round = synchronize(_base, _base, added);

    for (final side in [round.phone, round.pc]) {
      expect(side.playlists.single.trackIds, ['w', 'k', 'm']);
    }
  });

  test('na primeira vez um progresso vale sobre o começo', () {
    final round = synchronize(
      null,
      library([track('a', position: 40)]),
      library([track('a')]),
    );

    expect(round.pc.tracks.single.lastPositionSeconds, 40);
  });
}
