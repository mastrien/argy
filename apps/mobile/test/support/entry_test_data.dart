import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';

/// Uma faixa do usuário; sem [filePath] é uma entrada sem áudio.
NewMediaItemRecord entryRecord(
  String id, {
  String url = 'https://youtu.be/abc',
  int durationSeconds = 200,
  String filePath = '',
  String? audioHash,
  MediaCategory? category = MediaCategory.podcast,
}) => NewMediaItemRecord(
  id: id,
  title: 'Meu nome',
  author: 'Minha banda',
  sourceUrl: url,
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: durationSeconds,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: filePath,
  createdAtEpochMs: 1,
  audioHash: audioHash,
  manualCategory: category,
);

MediaItem entryItem(String id, {String filePath = ''}) => MediaItem(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: 100,
  category: MediaCategory.music,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: filePath,
  lastPositionSeconds: 0,
  createdAtEpochMs: 1,
);
