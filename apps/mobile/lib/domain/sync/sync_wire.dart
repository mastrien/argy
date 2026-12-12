import '../media/audio_output_format.dart';
import '../media/media_category.dart';
import '../media/media_source_provider.dart';
import 'sync_library.dart';
import 'sync_pairing.dart';
import 'sync_side_changes.dart';

/// Limites do que o computador aceita (sync_protocol.rs).
const int _maxTextUnits = 500;
const int _maxUrlUnits = 2000;
const int _maxIdUnits = 100;
const int _maxSeconds = 7 * 24 * 3600;
const int _maxItems = 20000;

/// Biblioteca vinda da rede ou do estado base: nada é confiável. Lança
/// [FormatException] no primeiro campo fora do esperado.
SyncLibrary parseSyncLibrary(Object? json) {
  if (json case {
    'protocolVersion': final int version,
    'tracks': final List<Object?> tracks,
    'playlists': final List<Object?> playlists,
  } when version == syncProtocolVersion) {
    if (tracks.length > _maxItems || playlists.length > _maxItems) {
      throw const FormatException('biblioteca grande demais');
    }
    return SyncLibrary(
      tracks: [for (final track in tracks) _parseTrack(track)],
      playlists: [for (final playlist in playlists) _parsePlaylist(playlist)],
    );
  }
  throw const FormatException('não é uma biblioteca do Argy');
}

String _id(Object? value) {
  if (value is String && value.isNotEmpty && value.length <= _maxIdUnits) {
    return value;
  }
  throw const FormatException('identificador inválido');
}

SyncTrack _parseTrack(Object? json) {
  if (json
      case final Map<String, Object?> fields &&
          {
            'id': final Object id,
            'title': final String title,
            'author': final String author,
            'sourceUrl': final String sourceUrl,
            'sourceProvider': final String provider,
            'durationSeconds': final int duration,
            'category': final String category,
            'isCategoryManual': final bool isManual,
            'audioFormat': final String format,
            'bitrateKbps': final int bitrate,
            'playbackStartSeconds': final int start,
            'lastPositionSeconds': final int position,
            'createdAtEpochMs': final int createdAt,
            'hasAudio': final bool hasAudio,
          }) {
    return SyncTrack(
      id: _id(id),
      title: title,
      author: author,
      sourceUrl: sourceUrl,
      sourceProvider: MediaSourceProvider.parseStoredValue(provider),
      durationSeconds: duration,
      category: MediaCategory.parseStoredValue(category),
      isCategoryManual: isManual,
      audioFormat: AudioOutputFormat.parseStoredValue(format),
      bitrateKbps: bitrate,
      createdAtEpochMs: createdAt,
      hasAudio: hasAudio,
      hasCover: fields['hasCover'] == true,
      audioHash: _optional<String>(fields['audioHash']),
      playbackStartSeconds: start,
      playbackEndSeconds: _optional<int>(fields['playbackEndSeconds']),
      lastPositionSeconds: position,
      lastPlayedAtEpochMs: _optional<int>(fields['lastPlayedAtEpochMs']),
    );
  }
  throw const FormatException('faixa inválida');
}

T? _optional<T>(Object? value) {
  if (value == null) return null;
  if (value is T) return value as T;
  throw const FormatException('campo de tipo inesperado');
}

SyncPlaylist _parsePlaylist(Object? json) {
  if (json case {
    'id': final Object id,
    'name': final String name,
    'createdAtEpochMs': final int createdAt,
    'trackIds': final List<Object?> trackIds,
  }) {
    return SyncPlaylist(
      id: _id(id),
      name: name,
      createdAtEpochMs: createdAt,
      trackIds: [for (final trackId in trackIds) _id(trackId)],
    );
  }
  throw const FormatException('playlist inválida');
}

/// O estado base, no mesmo formato do retrato do computador.
Map<String, Object?> encodeSyncLibrary(SyncLibrary library) => {
  'protocolVersion': syncProtocolVersion,
  'tracks': [for (final track in library.tracks) _encodeTrack(track)],
  'playlists': [for (final list in library.playlists) _encodePlaylist(list)],
};

Map<String, Object?> _encodeTrack(SyncTrack track) => {
  'id': track.id,
  'title': track.title,
  'author': track.author,
  'sourceUrl': track.sourceUrl,
  'sourceProvider': track.sourceProvider.storedValue,
  'durationSeconds': track.durationSeconds,
  'category': track.category.name,
  'isCategoryManual': track.isCategoryManual,
  'audioFormat': track.audioFormat.name,
  'bitrateKbps': track.bitrateKbps,
  'audioHash': track.audioHash,
  'playbackStartSeconds': track.playbackStartSeconds,
  'playbackEndSeconds': track.playbackEndSeconds,
  'lastPositionSeconds': track.lastPositionSeconds,
  'lastPlayedAtEpochMs': track.lastPlayedAtEpochMs,
  'createdAtEpochMs': track.createdAtEpochMs,
  'hasAudio': track.hasAudio,
  'hasCover': track.hasCover,
};

Map<String, Object?> _encodePlaylist(SyncPlaylist playlist) => {
  'id': playlist.id,
  'name': playlist.name,
  'createdAtEpochMs': playlist.createdAtEpochMs,
  'trackIds': playlist.trackIds,
};

/// O corpo do `apply`. Um valor fora dos limites faria o computador recusar o
/// lote inteiro, então tudo é ajustado antes de sair.
Map<String, Object?> encodeSyncChanges(SyncSideChanges changes) => {
  'newTracks': [
    for (final track in changes.newTracks)
      {..._encodeTrack(track), ..._accepted(track)},
  ],
  'removedEntryIds': changes.removedEntryIds,
  'tracks': [
    for (final track in changes.updatedTracks)
      {'id': track.id, ..._accepted(track)},
  ],
  'playlists': [
    for (final list in changes.savedPlaylists)
      {
        ..._encodePlaylist(list),
        'name': _text(list.name, ifEmpty: 'Playlist'),
        'createdAtEpochMs': list.createdAtEpochMs < 0
            ? 0
            : list.createdAtEpochMs,
        'trackIds': list.trackIds.toSet().toList(),
      },
  ],
  'removedPlaylistIds': changes.removedPlaylistIds,
};

Map<String, Object?> _accepted(SyncTrack track) {
  final start = track.playbackStartSeconds.clamp(0, _maxSeconds);
  final end = track.playbackEndSeconds;
  final hash = track.audioHash;
  return {
    'title': _text(track.title, ifEmpty: 'Sem título'),
    'author': _text(track.author),
    'category': track.category.name,
    'isCategoryManual': track.isCategoryManual,
    'playbackStartSeconds': start,
    'playbackEndSeconds': end != null && end > start && end <= _maxSeconds
        ? end
        : null,
    'lastPositionSeconds': track.lastPositionSeconds.clamp(0, _maxSeconds),
    'sourceUrl': track.sourceUrl.length > _maxUrlUnits ? '' : track.sourceUrl,
    'durationSeconds': track.durationSeconds.clamp(0, _maxSeconds),
    'bitrateKbps': allowedAudioBitratesKbps.contains(track.bitrateKbps)
        ? track.bitrateKbps
        : allowedAudioBitratesKbps.last,
    'audioHash': hash != null && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash)
        ? hash
        : null,
    'createdAtEpochMs': track.createdAtEpochMs < 0 ? 0 : track.createdAtEpochMs,
  };
}

String _text(String raw, {String ifEmpty = ''}) {
  var clean = raw.replaceAll(RegExp(r'[\x00-\x1f]'), ' ').trim();
  if (clean.length > _maxTextUnits) {
    // Sem cortar um par substituto ao meio.
    final splitsPair = (clean.codeUnitAt(_maxTextUnits - 1) & 0xFC00) == 0xD800;
    clean = clean.substring(0, _maxTextUnits - (splitsPair ? 1 : 0)).trim();
  }
  return clean.isEmpty ? ifEmpty : clean;
}
