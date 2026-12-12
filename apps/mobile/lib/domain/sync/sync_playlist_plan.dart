import 'sync_library.dart';
import 'sync_side_changes.dart';
import 'sync_three_way.dart';

/// Devolve as playlists em comum e anota o que cada lado precisa mudar.
/// [trackIds] são as faixas que continuam existindo; [phoneLost] e [pcLost],
/// as da base cuja faixa aquele lado apagou.
List<SyncPlaylist> planSyncPlaylists({
  required List<SyncPlaylist> base,
  required List<SyncPlaylist> phone,
  required List<SyncPlaylist> pc,
  required SyncSideChanges phoneChanges,
  required SyncSideChanges pcChanges,
  required Set<String> trackIds,
  required Set<String> phoneLost,
  required Set<String> pcLost,
}) {
  final before = {for (final list in base) list.id: list};
  final onPhone = {for (final list in phone) list.id: list};
  final onPc = {for (final list in pc) list.id: list};
  final result = <SyncPlaylist>[];
  for (final id in {...onPc.keys, ...onPhone.keys}) {
    final mine = onPhone[id];
    final other = onPc[id];
    // Estava nos dois e sumiu de um: foi excluída lá.
    if ((mine == null || other == null) && before.containsKey(id)) {
      (mine == null ? pcChanges : phoneChanges).removedPlaylistIds.add(id);
      continue;
    }
    final merged = _merge(
      before[id],
      mine,
      other,
      trackIds,
      phoneLost: phoneLost,
      pcLost: pcLost,
    );
    if (merged == null) continue;
    _saveIfDifferent(mine, merged, phoneChanges);
    _saveIfDifferent(other, merged, pcChanges);
    result.add(merged);
  }
  return result;
}

SyncPlaylist? _merge(
  SyncPlaylist? base,
  SyncPlaylist? phone,
  SyncPlaylist? pc,
  Set<String> trackIds, {
  required Set<String> phoneLost,
  required Set<String> pcLost,
}) {
  final source = pc ?? phone;
  if (source == null) return null;
  final isShared = phone != null && pc != null;
  final before = base?.trackIds;
  final ids = isShared
      ? mergePlaylistTracks(
          before,
          _restoreDeleted(phone.trackIds, before, phoneLost),
          _restoreDeleted(pc.trackIds, before, pcLost),
        )
      : source.trackIds;
  return SyncPlaylist(
    id: source.id,
    name: isShared
        ? mergeThreeWay(base?.name, phone.name, pc.name)
        : source.name,
    createdAtEpochMs: source.createdAtEpochMs,
    trackIds: [
      for (final id in ids)
        if (trackIds.contains(id)) id,
    ],
  );
}

void _saveIfDifferent(
  SyncPlaylist? current,
  SyncPlaylist next,
  SyncSideChanges side,
) {
  final isSame =
      current != null &&
      current.name == next.name &&
      _isSameList(current.trackIds, next.trackIds);
  if (!isSame) side.savedPlaylists.add(next);
}

/// Apagar uma faixa a tira das playlists daquele aparelho (cascata do banco).
/// Isso não é tirar da playlist: ela volta ao lugar que tinha na base.
List<String> _restoreDeleted(
  List<String> side,
  List<String>? base,
  Set<String> lost,
) {
  final result = [...side];
  var after = 0;
  for (final id in base ?? const <String>[]) {
    final at = result.indexOf(id);
    if (at >= 0) {
      after = at + 1;
    } else if (lost.contains(id)) {
      result.insert(after++, id);
    }
  }
  return result;
}

/// Remoções propagam; se os dois mudaram, fica a ordem do computador seguida
/// das adições do celular.
List<String> mergePlaylistTracks(
  List<String>? base,
  List<String> phone,
  List<String> pc,
) {
  if (_isSameList(phone, pc)) return pc;
  if (base != null && _isSameList(phone, base)) return pc;
  if (base != null && _isSameList(pc, base)) return phone;
  final removed = {
    for (final id in base ?? const <String>[])
      if (!phone.contains(id) || !pc.contains(id)) id,
  };
  return [
    for (final id in pc)
      if (!removed.contains(id)) id,
    for (final id in phone)
      if (!removed.contains(id) && !pc.contains(id)) id,
  ];
}

bool _isSameList(List<String> left, List<String> right) =>
    left.length == right.length &&
    Iterable<int>.generate(left.length).every((i) => left[i] == right[i]);
