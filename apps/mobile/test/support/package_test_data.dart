import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/package/music_package_manifest.dart';

PackageTrack packageTrack(
  String id, {
  String title = 'Faixa',
  String author = 'Autor',
  AudioOutputFormat format = AudioOutputFormat.mp3,
  bool hasCover = false,
  bool isCategoryManual = false,
  MediaCategory category = MediaCategory.music,
  String sourceUrl = '',
  int durationSeconds = 200,
  int createdAtEpochMs = 1000,
}) => PackageTrack(
  id: id,
  title: title,
  author: author,
  category: category,
  isCategoryManual: isCategoryManual,
  sourceProvider: MediaSourceProvider.youtube,
  sourceUrl: sourceUrl,
  durationSeconds: durationSeconds,
  audioFormat: format,
  bitrateKbps: 192,
  audioEntry: 'audio/$id.${format.name}',
  coverEntry: hasCover ? 'covers/$id.jpg' : null,
  createdAtEpochMs: createdAtEpochMs,
);

MusicPackageManifest packageManifest(List<PackageTrack> tracks) =>
    MusicPackageManifest(
      createdAtEpochMs: 1,
      appVersion: '0.2.0',
      tracks: tracks,
    );

/// JSON válido de um pacote com uma faixa, para os testes alterarem um campo.
Map<String, Object?> validManifestJson() =>
    packageManifest([packageTrack('a')]).toJson();

Map<String, Object?> firstTrackOf(Map<String, Object?> manifest) =>
    (manifest['tracks']! as List<Object?>).first! as Map<String, Object?>;
