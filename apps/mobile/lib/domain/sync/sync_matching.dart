import 'sync_library.dart';

const int _durationToleranceSeconds = 2;

/// Faixas com `id` diferente que são a mesma música: `id` do celular para o
/// do computador. Só vale par único dos dois lados (docs/spec-sync.md, seção 3).
Map<String, String> matchSameSongs(List<SyncTrack> phone, List<SyncTrack> pc) {
  final phoneIds = {for (final track in phone) track.id};
  final pcIds = {for (final track in pc) track.id};
  var phoneLeft = [
    for (final track in phone)
      if (!pcIds.contains(track.id)) track,
  ];
  var pcLeft = [
    for (final track in pc)
      if (!phoneIds.contains(track.id)) track,
  ];
  final renames = <String, String>{};
  for (final keyOf in [_hashKey, _sourceKey]) {
    final matched = _uniquePairs(phoneLeft, pcLeft, keyOf);
    renames.addAll(matched);
    phoneLeft = [
      for (final track in phoneLeft)
        if (!matched.containsKey(track.id)) track,
    ];
    final taken = matched.values.toSet();
    pcLeft = [
      for (final track in pcLeft)
        if (!taken.contains(track.id)) track,
    ];
  }
  return renames;
}

Object? _hashKey(SyncTrack track) => track.audioHash;

Object? _sourceKey(SyncTrack track) =>
    track.sourceUrl.isEmpty ? null : (track.sourceProvider, track.sourceUrl);

Map<String, String> _uniquePairs(
  List<SyncTrack> phone,
  List<SyncTrack> pc,
  Object? Function(SyncTrack track) keyOf,
) {
  final byKey = <Object, List<SyncTrack>>{};
  for (final track in pc) {
    if (keyOf(track) case final key?) (byKey[key] ??= []).add(track);
  }
  final phoneCount = <Object, int>{};
  for (final track in phone) {
    if (keyOf(track) case final key?) {
      phoneCount[key] = (phoneCount[key] ?? 0) + 1;
    }
  }
  return {
    for (final track in phone)
      if (keyOf(track) case final key?)
        if (phoneCount[key] == 1)
          if (byKey[key] case [final other])
            if ((other.durationSeconds - track.durationSeconds).abs() <=
                _durationToleranceSeconds)
              track.id: other.id,
  };
}

/// A biblioteca do celular já com os `id` adotados do computador.
SyncLibrary adoptSyncIds(SyncLibrary library, Map<String, String> renames) {
  String renamed(String id) => renames[id] ?? id;
  return SyncLibrary(
    tracks: [
      for (final track in library.tracks) track.copyWith(id: renamed(track.id)),
    ],
    playlists: [
      for (final playlist in library.playlists)
        SyncPlaylist(
          id: playlist.id,
          name: playlist.name,
          createdAtEpochMs: playlist.createdAtEpochMs,
          trackIds: {for (final id in playlist.trackIds) renamed(id)}.toList(),
        ),
    ],
  );
}
