import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/sync/sync_library.dart';
import 'package:argy/domain/sync/sync_matching.dart';
import 'package:argy/domain/sync/sync_plan.dart';
import 'package:argy/domain/sync/sync_side_changes.dart';

SyncTrack track(
  String id, {
  String? title,
  String author = 'Autor',
  String? url,
  String? hash,
  int duration = 100,
  MediaCategory category = MediaCategory.music,
  bool manual = false,
  int start = 0,
  int? end,
  int position = 0,
  int? playedAt,
  bool audio = true,
}) => SyncTrack(
  id: id,
  title: title ?? 'Faixa $id',
  author: author,
  sourceUrl: url ?? 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: duration,
  category: category,
  isCategoryManual: manual,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  createdAtEpochMs: 1,
  hasAudio: audio,
  audioHash: hash,
  playbackStartSeconds: start,
  playbackEndSeconds: end,
  lastPositionSeconds: position,
  lastPlayedAtEpochMs: playedAt,
);

SyncPlaylist list(String id, List<String> trackIds, {String name = 'Lista'}) =>
    SyncPlaylist(id: id, name: name, createdAtEpochMs: 1, trackIds: trackIds);

SyncLibrary library([
  List<SyncTrack> tracks = const [],
  List<SyncPlaylist> playlists = const [],
]) => SyncLibrary(tracks: tracks, playlists: playlists);

/// O que um aparelho fica sendo depois de obedecer ao plano.
SyncLibrary applyChanges(SyncLibrary side, SyncSideChanges changes) {
  final tracks = {for (final item in side.tracks) item.id: item};
  changes.removedEntryIds.forEach(tracks.remove);
  for (final item in [...changes.newTracks, ...changes.updatedTracks]) {
    tracks[item.id] = item;
  }
  final playlists = {for (final item in side.playlists) item.id: item};
  changes.removedPlaylistIds.forEach(playlists.remove);
  for (final item in changes.savedPlaylists) {
    playlists[item.id] = item;
  }
  return library(tracks.values.toList(), [
    for (final item in playlists.values)
      list(item.id, [
        for (final id in item.trackIds)
          if (tracks.containsKey(id)) id,
      ], name: item.name),
  ]);
}

typedef SyncRound = ({SyncPlan plan, SyncLibrary phone, SyncLibrary pc});

/// Uma sincronização inteira: os dois aplicam o que o plano pede.
SyncRound synchronize(SyncLibrary? base, SyncLibrary phone, SyncLibrary pc) {
  final plan = planSync(base: base, phone: phone, pc: pc);
  return (
    plan: plan,
    phone: applyChanges(adoptSyncIds(phone, plan.renames), plan.phone),
    pc: applyChanges(pc, plan.pc),
  );
}
