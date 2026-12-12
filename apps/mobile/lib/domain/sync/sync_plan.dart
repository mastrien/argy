import 'sync_library.dart';
import 'sync_matching.dart';
import 'sync_playlist_plan.dart';
import 'sync_side_changes.dart';
import 'sync_track_merge.dart';

final class SyncPlan {
  const SyncPlan({
    required this.renames,
    required this.phone,
    required this.pc,
    required this.nextBase,
  });

  /// `id` que o celular troca pelo do computador, antes de aplicar o resto.
  final Map<String, String> renames;
  final SyncSideChanges phone;
  final SyncSideChanges pc;

  /// O estado em comum; só guarde depois que os dois lados aplicarem.
  final SyncLibrary nextBase;
}

Map<String, T> _byId<T>(Iterable<T> items, String Function(T item) idOf) => {
  for (final item in items) idOf(item): item,
};

/// Mesclagem em três vias entre a última sincronização, o celular e o PC.
SyncPlan planSync({
  required SyncLibrary? base,
  required SyncLibrary phone,
  required SyncLibrary pc,
}) {
  final renames = matchSameSongs(phone.tracks, pc.tracks);
  final adopted = adoptSyncIds(phone, renames);
  final ours = SyncSideChanges();
  final theirs = SyncSideChanges();
  final tracks = _planTracks(base, adopted, pc, ours, theirs);
  final playlists = planSyncPlaylists(
    base: base?.playlists ?? const [],
    phone: adopted.playlists,
    pc: pc.playlists,
    phoneChanges: ours,
    pcChanges: theirs,
    trackIds: {for (final track in tracks) track.id},
  );
  return SyncPlan(
    renames: renames,
    phone: ours,
    pc: theirs,
    nextBase: SyncLibrary(tracks: tracks, playlists: playlists),
  );
}

List<SyncTrack> _planTracks(
  SyncLibrary? base,
  SyncLibrary phone,
  SyncLibrary pc,
  SyncSideChanges ours,
  SyncSideChanges theirs,
) {
  final before = _byId(base?.tracks ?? <SyncTrack>[], (track) => track.id);
  final onPhone = _byId(phone.tracks, (track) => track.id);
  final onPc = _byId(pc.tracks, (track) => track.id);
  final result = <SyncTrack>[];

  void onlyOn(SyncTrack track, SyncSideChanges own, SyncSideChanges other) {
    // Uma entrada sem áudio cujo par foi excluído sai: não há o que guardar.
    if (!track.hasAudio && before.containsKey(track.id)) {
      own.removedEntryIds.add(track.id);
      return;
    }
    other.newTracks.add(track.copyWith(hasAudio: false, hasCover: false));
    result.add(track);
  }

  for (final id in {...onPc.keys, ...onPhone.keys}) {
    switch ((onPhone[id], onPc[id])) {
      case (final SyncTrack mine, final SyncTrack other):
        final merged = mergeSyncTrack(before[id], mine, other);
        if (merged.editable != mine.editable) {
          ours.updatedTracks.add(applyMergedTrack(mine, merged));
        }
        if (merged.editable != other.editable) {
          theirs.updatedTracks.add(applyMergedTrack(other, merged));
        }
        result.add(merged);
      case (final SyncTrack mine, null):
        onlyOn(mine, ours, theirs);
      case (null, final SyncTrack other):
        onlyOn(other, theirs, ours);
      case (null, null):
        break;
    }
  }
  return result;
}
