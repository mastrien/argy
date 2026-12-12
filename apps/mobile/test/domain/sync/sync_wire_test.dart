import 'dart:convert';

import 'package:argy/domain/sync/sync_library.dart';
import 'package:argy/domain/sync/sync_side_changes.dart';
import 'package:argy/domain/sync/sync_wire.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sync_test_support.dart';

Object? _roundTrip(Object value) => jsonDecode(jsonEncode(value));

void main() {
  test('o estado base volta como foi gravado', () {
    final original = library(
      [track('a', hash: 'f' * 64, start: 1, end: 9, position: 3, playedAt: 4)],
      [
        list('p', ['a']),
      ],
    );

    final restored = parseSyncLibrary(_roundTrip(encodeSyncLibrary(original)));

    expect(encodeSyncLibrary(restored), encodeSyncLibrary(original));
    expect(restored.tracks.single.lastPlayedAtEpochMs, 4);
  });

  test('recusa o que não é uma biblioteca do Argy', () {
    Map<String, Object?> valid() => encodeSyncLibrary(
      library(
        [track('a')],
        [
          list('p', ['a']),
        ],
      ),
    );
    final broken = <Object?>[
      null,
      [],
      {...valid(), 'protocolVersion': 2},
      {...valid(), 'tracks': 1},
      {
        ...valid(),
        'playlists': [
          {'id': 'p'},
        ],
      },
    ];
    for (final (key, value) in [
      ('id', ''),
      ('id', 'x' * 101),
      ('title', 7),
      ('category', 'x'),
      ('sourceProvider', 'x'),
      ('audioFormat', 'x'),
      ('playbackEndSeconds', 'x'),
      ('hasAudio', 'sim'),
    ]) {
      final json = _roundTrip(valid())! as Map<String, Object?>;
      ((json['tracks']! as List).single as Map)[key] = value;
      broken.add(json);
    }
    for (final json in broken) {
      expect(
        () => parseSyncLibrary(json),
        throwsFormatException,
        reason: '$json',
      );
    }
  });

  test('ajusta o que o computador recusaria', () {
    final changes = SyncSideChanges()
      ..newTracks.add(
        track(
          'a',
          title: ' \n ',
          hash: 'curto',
          url: 'x' * 2001,
          start: 9,
          end: 3,
          position: -5,
          duration: 1 << 40,
          audio: false,
        ),
      )
      ..updatedTracks.add(track('b', title: '${'a' * 499}\u{1F3B5}'))
      ..savedPlaylists.add(list('p', ['a', 'a'], name: '\t'));

    final wire =
        _roundTrip(encodeSyncChanges(changes))! as Map<String, Object?>;

    final created = (wire['newTracks']! as List).single as Map;
    expect(created['title'], 'Sem título');
    expect(created['audioHash'], isNull);
    expect(created['sourceUrl'], '');
    expect(created['playbackEndSeconds'], isNull);
    expect(created['lastPositionSeconds'], 0);
    expect(created['durationSeconds'], 604800);
    expect(created['hasAudio'], isFalse);
    final updated = (wire['tracks']! as List).single as Map;
    expect(updated['title'], 'a' * 499);
    final playlist = (wire['playlists']! as List).single as Map;
    expect(playlist['name'], 'Playlist');
    expect(playlist['trackIds'], ['a']);
  });

  test('o envio usa os nomes que o computador lê', () {
    final wire = encodeSyncChanges(SyncSideChanges());

    expect(wire.keys, [
      'newTracks',
      'removedEntryIds',
      'tracks',
      'playlists',
      'removedPlaylistIds',
    ]);
    expect(const SyncLibrary().tracks, isEmpty);
  });
}
