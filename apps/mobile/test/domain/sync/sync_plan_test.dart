import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/sync/sync_library.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

SyncTrack _only(SyncLibrary side) => side.tracks.single;

void main() {
  group('faixas nos dois lados', () {
    final base = library([track('a')]);

    test('vale o lado que mudou', () {
      final fromPhone = synchronize(
        base,
        library([track('a', title: 'Novo', position: 30)]),
        base,
      );
      expect(_only(fromPhone.pc).title, 'Novo');
      expect(_only(fromPhone.pc).lastPositionSeconds, 30);
      expect(fromPhone.plan.phone.isEmpty, isTrue);

      final fromPc = synchronize(
        base,
        base,
        library([track('a', title: 'Do PC', start: 5, end: 90)]),
      );
      expect(_only(fromPc.phone).title, 'Do PC');
      expect(_only(fromPc.phone).playbackStartSeconds, 5);
      expect(_only(fromPc.phone).playbackEndSeconds, 90);
      expect(fromPc.plan.pc.isEmpty, isTrue);
    });

    test('campos diferentes mudados em cada lado se somam', () {
      final round = synchronize(
        base,
        library([track('a', title: 'Novo')]),
        library([track('a', category: MediaCategory.podcast, manual: true)]),
      );

      for (final side in [round.phone, round.pc]) {
        expect(_only(side).title, 'Novo');
        expect(_only(side).category, MediaCategory.podcast);
        expect(_only(side).isCategoryManual, isTrue);
      }
    });

    test('no mesmo campo vale o PC', () {
      final round = synchronize(
        base,
        library([track('a', title: 'Celular', start: 1)]),
        library([track('a', title: 'PC', start: 2)]),
      );

      expect(_only(round.phone).title, 'PC');
      expect(_only(round.phone).playbackStartSeconds, 2);
    });

    test('na posição vale quem ouviu por último', () {
      for (final (phonePlayed, pcPlayed, expected) in [
        (20, 10, 111),
        (10, 20, 222),
        (null, null, 222),
      ]) {
        final round = synchronize(
          base,
          library([track('a', position: 111, playedAt: phonePlayed)]),
          library([track('a', position: 222, playedAt: pcPlayed)]),
        );
        expect(_only(round.phone).lastPositionSeconds, expected);
        expect(_only(round.pc).lastPositionSeconds, expected);
      }
    });

    test('na primeira vez o ajuste feito à mão não se perde', () {
      final round = synchronize(
        null,
        library([
          track('a', category: MediaCategory.podcast, manual: true, start: 9),
        ]),
        library([track('a', title: 'PC')]),
      );

      expect(_only(round.pc).category, MediaCategory.podcast);
      expect(_only(round.pc).playbackStartSeconds, 9);
      expect(_only(round.phone).title, 'PC');
    });
  });

  group('faixas em um lado só', () {
    test(
      'viram entrada sem áudio no outro, sem perder o áudio de quem tem',
      () {
        final round = synchronize(
          null,
          library([track('cel')]),
          library([track('pc')]),
        );

        bool audio(SyncLibrary side, String id) =>
            side.tracks.firstWhere((item) => item.id == id).hasAudio;
        expect(audio(round.phone, 'cel'), isTrue);
        expect(audio(round.phone, 'pc'), isFalse);
        expect(audio(round.pc, 'pc'), isTrue);
        expect(audio(round.pc, 'cel'), isFalse);
      },
    );

    test('excluir não propaga: volta como entrada sem áudio', () {
      final base = library([track('a')]);

      final round = synchronize(base, library(), base);

      expect(_only(round.phone).hasAudio, isFalse);
      expect(_only(round.pc).hasAudio, isTrue);
      expect(round.plan.pc.isEmpty, isTrue);
    });

    test('excluída de onde tinha o áudio, a entrada vazia some', () {
      final base = library([track('a')]);

      final round = synchronize(
        base,
        library([track('a', audio: false)]),
        library(),
      );

      expect(round.phone.tracks, isEmpty);
      expect(round.pc.tracks, isEmpty);
      expect(round.plan.phone.removedEntryIds, ['a']);
      expect(round.plan.nextBase.tracks, isEmpty);
    });

    test('nunca se pede para remover uma faixa com áudio', () {
      final base = library([track('a'), track('b')]);

      final plan = synchronize(base, library([track('a')]), library()).plan;

      expect(plan.phone.removedEntryIds, isEmpty);
      expect(plan.pc.removedEntryIds, isEmpty);
    });
  });

  group('playlists', () {
    final tracks = [track('a'), track('b'), track('c'), track('d')];
    SyncLibrary side(List<SyncPlaylist> lists) => library(tracks, lists);
    List<String> ids(SyncLibrary library) => library.playlists.single.trackIds;

    test('criada de um lado chega ao outro; excluída some do outro', () {
      final created = synchronize(
        side([]),
        side([
          list('p', ['a']),
        ]),
        side([]),
      );
      expect(ids(created.pc), ['a']);

      final base = side([
        list('p', ['a']),
      ]);
      final removed = synchronize(base, side([]), base);
      expect(removed.pc.playlists, isEmpty);
      expect(removed.plan.pc.removedPlaylistIds, ['p']);
      final other = synchronize(base, base, side([]));
      expect(other.phone.playlists, isEmpty);
    });

    test('nome e faixas mudados em um lado vão para o outro', () {
      final base = side([
        list('p', ['a', 'b']),
      ]);

      final round = synchronize(
        base,
        side([
          list('p', ['b', 'a', 'c'], name: 'Viagem'),
        ]),
        base,
      );

      expect(round.pc.playlists.single.name, 'Viagem');
      expect(ids(round.pc), ['b', 'a', 'c']);
    });

    test('mudada nos dois: ordem do PC, adições do celular, remoções', () {
      final base = side([
        list('p', ['a', 'b']),
      ]);

      final round = synchronize(
        base,
        side([
          list('p', ['a', 'b', 'c'], name: 'Celular'),
        ]),
        side([
          list('p', ['d', 'a'], name: 'PC'),
        ]),
      );

      expect(ids(round.phone), ['d', 'a', 'c']);
      expect(ids(round.pc), ['d', 'a', 'c']);
      expect(round.phone.playlists.single.name, 'PC');
    });

    test('sem base, as duas listas se unem', () {
      final round = synchronize(
        null,
        side([
          list('p', ['c', 'a']),
        ]),
        side([
          list('p', ['b', 'a']),
        ]),
      );

      expect(ids(round.phone), ['b', 'a', 'c']);
    });
  });

  group('apagar uma faixa num aparelho', () {
    final three = [track('a'), track('b'), track('c')];
    final base = library(three, [
      list('p', ['a', 'b', 'c']),
    ]);
    SyncLibrary without(String id, List<String> order) => library(
      [
        for (final item in three)
          if (item.id != id) item,
      ],
      [list('p', order)],
    );
    List<String> ids(SyncLibrary side) => side.playlists.single.trackIds;

    test('não a tira da playlist de ninguém', () {
      for (final (phone, pc) in [
        (without('b', ['a', 'c']), base),
        (base, without('b', ['a', 'c'])),
      ]) {
        final round = synchronize(base, phone, pc);
        expect(ids(round.phone), ['a', 'b', 'c']);
        expect(ids(round.pc), ['a', 'b', 'c']);
      }
    });

    test('mantém a ordem que o outro lado mudou', () {
      final reordered = library(three, [
        list('p', ['c', 'b', 'a']),
      ]);

      final round = synchronize(base, without('b', ['a', 'c']), reordered);

      expect(ids(round.phone), ['c', 'b', 'a']);
      expect(ids(round.pc), ['c', 'b', 'a']);
    });

    test('tirar da playlist sem apagar continua propagando', () {
      final removed = library(three, [
        list('p', ['a', 'c']),
      ]);

      final round = synchronize(base, removed, base);

      expect(ids(round.pc), ['a', 'c']);
    });

    test('apagada nos dois, sai da playlist', () {
      final gone = without('b', ['a', 'c']);

      final round = synchronize(base, gone, gone);

      expect(ids(round.pc), ['a', 'c']);
      expect(round.plan.nextBase.playlists.single.trackIds, ['a', 'c']);
    });
  });

  test('baixar de novo antes de sincronizar não apaga os ajustes do PC', () {
    final tuned = track(
      'y',
      url: 'u',
      title: 'Meu nome',
      category: MediaCategory.podcast,
      manual: true,
      start: 30,
      end: 90,
      position: 50,
    );
    final base = library(
      [tuned],
      [
        list('p', ['y']),
      ],
    );

    final round = synchronize(
      base,
      library([track('z', url: 'u')], [list('p', [])]),
      base,
    );

    expect(round.plan.renames, {'z': 'y'});
    for (final side in [round.phone, round.pc]) {
      expect(_only(side).editable, tuned.editable);
      expect(side.playlists.single.trackIds, ['y']);
    }
  });

  test('autor e data de reprodução também são mesclados', () {
    final base = library([track('a')]);

    final round = synchronize(
      base,
      library([track('a', author: 'Banda', playedAt: 30)]),
      library([track('a', playedAt: 10)]),
    );

    expect(_only(round.pc).author, 'Banda');
    expect(round.plan.nextBase.tracks.single.lastPlayedAtEpochMs, 30);
  });

  test('com base, um corte mudado nos dois fica com o do PC', () {
    final base = library([track('a', start: 3)]);

    final round = synchronize(
      base,
      library([track('a', start: 7)]),
      library([track('a')]),
    );

    expect(_only(round.phone).playbackStartSeconds, 0);
  });
}
