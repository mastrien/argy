import '../argy_error.dart';
import '../media/audio_output_format.dart';
import '../media/media_category.dart';
import '../media/media_source_provider.dart';

const String musicPackageFormatName = 'argy-music-package';
const int musicPackageFormatVersion = 1;
const String musicPackageManifestEntry = 'manifest.json';
const int maxPackageTracks = 5000;
const int maxPackageManifestBytes = 8 * 1024 * 1024;
const int maxPackageTextLength = 500;
const int maxPackageEntryBytes = 1024 * 1024 * 1024;
const int maxPackageTotalBytes = 8 * 1024 * 1024 * 1024;

// Nomes de entrada fixos e simples: o app grava onde ele decide, nunca em um
// caminho vindo do pacote.
final RegExp _audioEntry = RegExp(
  r'^audio/[A-Za-z0-9_-]{1,64}\.(mp3|m4a|opus|flac)$',
);
final RegExp _coverEntry = RegExp(
  r'^covers/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png|webp)$',
);

final class PackageTrack {
  const PackageTrack({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.isCategoryManual,
    required this.sourceProvider,
    required this.sourceUrl,
    required this.durationSeconds,
    required this.audioFormat,
    required this.bitrateKbps,
    required this.audioEntry,
    required this.createdAtEpochMs,
    this.coverEntry,
    this.audioHash,
  });

  final String id;
  final String title;
  final String author;
  final MediaCategory category;
  final bool isCategoryManual;
  final MediaSourceProvider sourceProvider;
  final String sourceUrl;
  final int durationSeconds;
  final AudioOutputFormat audioFormat;
  final int bitrateKbps;
  final String audioEntry;
  final String? coverEntry;
  final String? audioHash;
  final int createdAtEpochMs;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'category': category.name,
    'isCategoryManual': isCategoryManual,
    'sourceProvider': sourceProvider.storedValue,
    'sourceUrl': sourceUrl,
    'durationSeconds': durationSeconds,
    'audioFormat': audioFormat.name,
    'bitrateKbps': bitrateKbps,
    'audioEntry': audioEntry,
    'coverEntry': coverEntry,
    if (audioHash != null) 'audioHash': audioHash,
    'createdAtEpochMs': createdAtEpochMs,
  };
}

/// Lista o conteúdo do pacote. Quem a lê não confia em nada dela: tudo passa
/// por [MusicPackageManifest.fromJson].
final class MusicPackageManifest {
  const MusicPackageManifest({
    required this.createdAtEpochMs,
    required this.appVersion,
    required this.tracks,
  });

  final int createdAtEpochMs;
  final String appVersion;
  final List<PackageTrack> tracks;

  Map<String, Object?> toJson() => {
    'format': musicPackageFormatName,
    'formatVersion': musicPackageFormatVersion,
    'createdAtEpochMs': createdAtEpochMs,
    'appVersion': appVersion,
    'tracks': [for (final track in tracks) track.toJson()],
  };

  /// Falhas são lançadas como `ArgyInvalidInputError`, com o motivo.
  factory MusicPackageManifest.fromJson(Object? json) {
    final root = _asMap(json, 'O manifesto');
    if (root['format'] != musicPackageFormatName) {
      throw const ArgyInvalidInputError(
        'O arquivo não é um pacote de músicas do Argy.',
      );
    }
    final version = _int(root, 'formatVersion');
    if (version > musicPackageFormatVersion) {
      throw const ArgyInvalidInputError(
        'O pacote foi criado por uma versão mais nova do Argy. Atualize o app.',
      );
    }
    if (version < 1) throw const ArgyInvalidInputError('Versão inválida.');
    final rawTracks = root['tracks'];
    if (rawTracks is! List<Object?>) {
      throw const ArgyInvalidInputError('O manifesto não lista as faixas.');
    }
    if (rawTracks.length > maxPackageTracks) {
      throw ArgyInvalidInputError(
        'O pacote tem faixas demais (o limite é $maxPackageTracks).',
      );
    }
    final tracks = [
      for (var i = 0; i < rawTracks.length; i++) _track(rawTracks[i], i + 1),
    ];
    _requireUnique(tracks);
    return MusicPackageManifest(
      createdAtEpochMs: _int(root, 'createdAtEpochMs'),
      appVersion: _text(root, 'appVersion', maxLength: 40),
      tracks: tracks,
    );
  }
}

PackageTrack _track(Object? raw, int position) {
  final map = _asMap(raw, 'A faixa $position');
  final format = _enum(AudioOutputFormat.values, map, 'audioFormat');
  final audioEntry = _entry(map, 'audioEntry', _audioEntry);
  if (!audioEntry.endsWith('.${format.name}')) {
    throw ArgyInvalidInputError(
      'A faixa $position diz ser ${format.name}, mas o arquivo é $audioEntry.',
    );
  }
  final cover = map['coverEntry'];
  final bitrate = _int(map, 'bitrateKbps');
  if (!allowedAudioBitratesKbps.contains(bitrate)) {
    throw ArgyInvalidInputError('A faixa $position tem bitrate inválido.');
  }
  final duration = _int(map, 'durationSeconds');
  if (duration < 0 || duration > 7 * 24 * 3600) {
    throw ArgyInvalidInputError('A faixa $position tem duração inválida.');
  }
  return PackageTrack(
    id: _text(map, 'id', maxLength: 100),
    title: _text(map, 'title', maxLength: maxPackageTextLength, required: true),
    author: _text(map, 'author', maxLength: maxPackageTextLength),
    category: _enum(MediaCategory.values, map, 'category'),
    isCategoryManual: map['isCategoryManual'] == true,
    sourceProvider: _provider(map),
    sourceUrl: _text(map, 'sourceUrl', maxLength: 2000),
    durationSeconds: duration,
    audioFormat: format,
    bitrateKbps: bitrate,
    audioEntry: audioEntry,
    coverEntry: cover == null ? null : _entry(map, 'coverEntry', _coverEntry),
    audioHash: _optionalAudioHash(map, position),
    createdAtEpochMs: _int(map, 'createdAtEpochMs'),
  );
}

String? _optionalAudioHash(Map<String, Object?> map, int position) {
  final raw = map['audioHash'];
  if (raw == null) return null;
  if (raw is! String || !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(raw)) {
    throw ArgyInvalidInputError(
      'A faixa $position tem hash de áudio inválido.',
    );
  }
  return raw.toLowerCase();
}

void _requireUnique(List<PackageTrack> tracks) {
  final ids = <String>{};
  final entries = <String>{};
  for (final track in tracks) {
    final used = [track.audioEntry, ?track.coverEntry];
    if (!ids.add(track.id) || used.any((entry) => !entries.add(entry))) {
      throw const ArgyInvalidInputError(
        'O pacote repete uma faixa ou um arquivo.',
      );
    }
  }
}

MediaSourceProvider _provider(Map<String, Object?> map) {
  final raw = map['sourceProvider'];
  for (final provider in MediaSourceProvider.values) {
    if (provider.storedValue == raw) return provider;
  }
  throw const ArgyInvalidInputError('Uma faixa tem origem desconhecida.');
}

T _enum<T extends Enum>(List<T> values, Map<String, Object?> map, String key) {
  final named = values.asNameMap()[map[key]];
  if (named == null) {
    throw ArgyInvalidInputError('Valor inválido em "$key".');
  }
  return named;
}

String _entry(Map<String, Object?> map, String key, RegExp pattern) {
  final value = map[key];
  if (value is! String || !pattern.hasMatch(value)) {
    throw ArgyInvalidInputError('Nome de arquivo inválido em "$key".');
  }
  return value;
}

Map<String, Object?> _asMap(Object? value, String what) {
  if (value is Map<String, Object?>) return value;
  throw ArgyInvalidInputError('$what está malformado.');
}

int _int(Map<String, Object?> map, String key) {
  final value = map[key];
  if (value is int) return value;
  throw ArgyInvalidInputError('Valor inválido em "$key".');
}

String _text(
  Map<String, Object?> map,
  String key, {
  required int maxLength,
  bool required = false,
}) {
  final value = map[key];
  if (value is! String) throw ArgyInvalidInputError('Falta "$key".');
  final clean = value.replaceAll(RegExp(r'[\u0000-\u001F]+'), ' ').trim();
  if (required && clean.isEmpty) {
    throw ArgyInvalidInputError('"$key" não pode ficar vazio.');
  }
  if (clean.length > maxLength) {
    throw ArgyInvalidInputError('"$key" é longo demais.');
  }
  return clean;
}

const String importTempFilePrefix = '.argy-import-';

/// Arquivo escondido na mesma pasta do destino: só ganha o nome final quando
/// termina de ser gravado.
String importTempPathFor(String audioPath) {
  final slash = audioPath.lastIndexOf('/');
  return '${audioPath.substring(0, slash + 1)}$importTempFilePrefix'
      '${audioPath.substring(slash + 1)}';
}
