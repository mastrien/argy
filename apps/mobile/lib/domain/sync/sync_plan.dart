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
  final history = _SyncHistory.of(base, renames);
  final ours = SyncSideChanges();
  final theirs = SyncSideChanges();
  final tracks = _planTracks(history, adopted, pc, ours, theirs);
  final playlists = planSyncPlaylists(
    base: history.base?.playlists ?? const [],
    phone: adopted.playlists,
    pc: pc.playlists,
    phoneChanges: ours,
    pcChanges: theirs,
    trackIds: {for (final track in tracks) track.id},
    phoneLost: {
      ..._missing(history.base, adopted),
      ...history.redownloadedOnPhone,
    },
    pcLost: {..._missing(history.base, pc), ...history.redownloadedOnPc},
  );
  return SyncPlan(
    renames: renames,
    phone: ours,
    pc: theirs,
    nextBase: SyncLibrary(tracks: tracks, playlists: playlists),
  );
}

/// A base vista com os `id` de agora, e quem baixou uma faixa de novo desde
/// então. Um registro baixado de novo tem só valores padrão: comparado com a
/// base, apagaria os ajustes do outro aparelho.
final class _SyncHistory {
  const _SyncHistory(
    this.base,
    this.redownloadedOnPhone,
    this.redownloadedOnPc,
  );

  factory _SyncHistory.of(SyncLibrary? base, Map<String, String> renames) {
    final known = {for (final track in base?.tracks ?? <SyncTrack>[]) track.id};
    final onPhone = <String>{};
    final onPc = <String, String>{};
    for (final MapEntry(key: phoneId, value: pcId) in renames.entries) {
      if (known.contains(pcId)) onPhone.add(pcId);
      // O celular ainda tem o registro da base; o PC é que tem um novo.
      if (known.contains(phoneId) && !known.contains(pcId)) {
        onPc[phoneId] = pcId;
      }
    }
    return _SyncHistory(
      base == null ? null : adoptSyncIds(base, onPc),
      onPhone,
      onPc.values.toSet(),
    );
  }

  final SyncLibrary? base;
  final Set<String> redownloadedOnPhone;
  final Set<String> redownloadedOnPc;

  SyncTrack merge(SyncTrack? recorded, SyncTrack phone, SyncTrack pc) {
    final onPhone = redownloadedOnPhone.contains(pc.id);
    final onPc = redownloadedOnPc.contains(pc.id);
    // Sem base, valem as regras entre os dois registros: nada que se fez
    // depois de baixar de novo (ouvir, cortar, categorizar) se perde.
    final merged = mergeSyncTrack(onPhone || onPc ? null : recorded, phone, pc);
    // Título e autor do registro novo são os da origem; o PC vence sem base,
    // então os do celular são repostos quando o novo é o dele.
    return onPc
        ? merged.copyWith(title: phone.title, author: phone.author)
        : merged;
  }
}

/// Faixas da base que este lado não tem mais.
Set<String> _missing(SyncLibrary? base, SyncLibrary side) {
  final present = {for (final track in side.tracks) track.id};
  return {
    for (final track in base?.tracks ?? <SyncTrack>[])
      if (!present.contains(track.id)) track.id,
  };
}

List<SyncTrack> _planTracks(
  _SyncHistory history,
  SyncLibrary phone,
  SyncLibrary pc,
  SyncSideChanges ours,
  SyncSideChanges theirs,
) {
  final before = _byId(
    history.base?.tracks ?? <SyncTrack>[],
    (track) => track.id,
  );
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
        final merged = history.merge(before[id], mine, other);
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
