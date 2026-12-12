import 'dart:math';

import 'package:argy/domain/sync/sync_library.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

const List<String> _ids = ['a', 'b', 'c', 'd', 'e'];

SyncLibrary _edit(Random random, SyncLibrary side, String device) {
  final tracks = {for (final item in side.tracks) item.id: item};
  final playlists = {for (final item in side.playlists) item.id: item};
  for (var step = 0; step < 4; step++) {
    final id = _ids[random.nextInt(_ids.length)];
    switch (random.nextInt(6)) {
      case 0:
        tracks.remove(id);
      case 1:
        tracks[id] ??= track(id);
      case 2:
        if (tracks[id] case final found?) {
          tracks[id] = found.copyWith(title: '$device$step');
        }
      case 3:
        if (tracks[id] case final found?) {
          tracks[id] = found.copyWith(
            lastPositionSeconds: random.nextInt(90),
            lastPlayedAtEpochMs: random.nextInt(1000),
          );
        }
      case 4:
        playlists['p$id'] = list('p$id', [
          for (final member in tracks.keys)
            if (random.nextBool()) member,
        ]);
      case 5:
        playlists.remove('p$id');
    }
  }
  return library(tracks.values.toList(), [
    for (final item in playlists.values)
      list(item.id, [
        for (final member in item.trackIds)
          if (tracks.containsKey(member)) member,
      ], name: item.name),
  ]);
}

Map<String, Object> _common(SyncLibrary side) => {
  for (final item in side.tracks) item.id: item.editable,
  for (final item in side.playlists)
    'lista ${item.id}': '${item.name}: ${item.trackIds.join(',')}',
};

/// Quem só apagou a faixa (e não mexeu mais na playlist) não a tira de lá.
void _expectDeletionKeptMembership(
  SyncLibrary? base,
  List<SyncLibrary> edited,
  SyncLibrary merged,
  String reason,
) {
  if (base == null) return;
  final tracks = {for (final item in merged.tracks) item.id};
  for (final previous in base.playlists) {
    final sides = [
      for (final side in edited)
        side.playlists.where((item) => item.id == previous.id).firstOrNull,
    ];
    if (sides.contains(null)) continue;
    final wasTakenOut = [
      for (final (index, side) in sides.indexed)
        for (final id in previous.trackIds)
          if (!side!.trackIds.contains(id) &&
              edited[index].tracks.any((item) => item.id == id))
            id,
    ];
    final after = merged.playlists.firstWhere((item) => item.id == previous.id);
    for (final id in previous.trackIds) {
      if (tracks.contains(id) && !wasTakenOut.contains(id)) {
        expect(
          after.trackIds,
          contains(id),
          reason: '$reason, lista ${after.id}',
        );
      }
    }
  }
}

void main() {
  // Sequências sorteadas, com semente fixa: os dois lados sempre se igualam,
  // uma nova sincronização não muda nada e nenhum áudio se perde.
  test('os dois lados convergem em qualquer sequência de mudanças', () {
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed);
      var phone = library();
      var pc = library();
      SyncLibrary? base;
      for (var round = 0; round < 5; round++) {
        final before = base;
        phone = _edit(random, phone, 'cel');
        pc = _edit(random, pc, 'pc');
        final edited = [phone, pc];
        final withAudio = [
          for (final side in [phone, pc])
            {
              for (final item in side.tracks)
                if (item.hasAudio) item.id,
            },
        ];

        final result = synchronize(base, phone, pc);
        phone = result.phone;
        pc = result.pc;
        base = result.plan.nextBase;

        final reason = 'semente $seed, rodada $round';
        expect(_common(phone), _common(pc), reason: reason);
        expect(_common(base), _common(pc), reason: reason);
        for (final (index, side) in [phone, pc].indexed) {
          final kept = {
            for (final item in side.tracks)
              if (item.hasAudio) item.id,
          };
          expect(kept, containsAll(withAudio[index]), reason: reason);
        }
        _expectDeletionKeptMembership(before, edited, result.pc, reason);
        final again = synchronize(base, phone, pc).plan;
        expect(again.phone.isEmpty && again.pc.isEmpty, isTrue, reason: reason);
      }
    }
  });
}
