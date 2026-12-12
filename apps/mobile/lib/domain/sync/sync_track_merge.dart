import 'sync_library.dart';
import 'sync_three_way.dart';

/// Mescla campo a campo (docs/spec-sync.md, seção 4). Devolve os dados comuns.
SyncTrack mergeSyncTrack(SyncTrack? base, SyncTrack phone, SyncTrack pc) {
  T pick<T>(T Function(SyncTrack track) field, {T Function()? conflict}) =>
      mergeThreeWay(
        base == null ? null : field(base),
        field(phone),
        field(pc),
        conflict: conflict,
      );

  final category = pick(
    (track) => (track.category, track.isCategoryManual),
    // A escolha feita à mão vale sobre a automática.
    conflict: () => phone.isCategoryManual && !pc.isCategoryManual
        ? (phone.category, true)
        : (pc.category, pc.isCategoryManual),
  );
  ({int start, int? end}) paddingOf(SyncTrack track) =>
      (start: track.playbackStartSeconds, end: track.playbackEndSeconds);
  final padding = pick(
    paddingOf,
    // Sem base, um corte ajustado vale sobre nenhum corte.
    conflict: () => base == null && paddingOf(pc) == (start: 0, end: null)
        ? paddingOf(phone)
        : paddingOf(pc),
  );
  final phonePlayed = phone.lastPlayedAtEpochMs ?? -1;
  final pcPlayed = pc.lastPlayedAtEpochMs ?? -1;
  return pc.copyWith(
    title: pick((track) => track.title),
    author: pick((track) => track.author),
    category: category.$1,
    isCategoryManual: category.$2,
    padding: padding,
    // Na posição vale quem ouviu por último; sem base nem datas que desempatem,
    // um progresso vale sobre o começo.
    lastPositionSeconds: pick(
      (track) => track.lastPositionSeconds,
      conflict: () {
        final isPhoneNewer = phonePlayed > pcPlayed;
        final isOnlyPhoneStarted =
            base == null &&
            phonePlayed == pcPlayed &&
            pc.lastPositionSeconds == 0;
        return isPhoneNewer || isOnlyPhoneStarted
            ? phone.lastPositionSeconds
            : pc.lastPositionSeconds;
      },
    ),
    lastPlayedAtEpochMs: phonePlayed > pcPlayed
        ? phone.lastPlayedAtEpochMs
        : pc.lastPlayedAtEpochMs,
  );
}

/// Quem [side] passa a ter: os dados comuns com o que é só dele.
SyncTrack applyMergedTrack(SyncTrack side, SyncTrack merged) => side.copyWith(
  title: merged.title,
  author: merged.author,
  category: merged.category,
  isCategoryManual: merged.isCategoryManual,
  padding: (start: merged.playbackStartSeconds, end: merged.playbackEndSeconds),
  lastPositionSeconds: merged.lastPositionSeconds,
);
