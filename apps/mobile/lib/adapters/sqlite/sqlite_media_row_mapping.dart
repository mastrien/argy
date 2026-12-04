import '../../domain/media/audio_output_format.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_source_provider.dart';

const String mediaItemColumns =
    'id, title, author, source_url, source_provider, duration_seconds, '
    'category, is_category_manual, audio_format, bitrate_kbps, file_path, '
    'cover_art_path, audio_hash, playback_start_seconds, '
    'playback_end_seconds, last_position_seconds, created_at_epoch_ms';

MediaItem mapMediaItemRow(Map<String, Object?> row) => MediaItem(
  id: row['id']! as String,
  title: row['title']! as String,
  author: row['author']! as String,
  sourceUrl: row['source_url']! as String,
  sourceProvider: MediaSourceProvider.parseStoredValue(
    row['source_provider']! as String,
  ),
  durationSeconds: row['duration_seconds']! as int,
  category: MediaCategory.parseStoredValue(row['category']! as String),
  isCategoryManual: (row['is_category_manual']! as int) == 1,
  audioFormat: AudioOutputFormat.parseStoredValue(
    row['audio_format']! as String,
  ),
  bitrateKbps: row['bitrate_kbps']! as int,
  filePath: row['file_path']! as String,
  coverArtPath: row['cover_art_path'] as String?,
  audioHash: row['audio_hash'] as String?,
  playbackStartSeconds: (row['playback_start_seconds'] as int?) ?? 0,
  playbackEndSeconds: row['playback_end_seconds'] as int?,
  lastPositionSeconds: row['last_position_seconds']! as int,
  createdAtEpochMs: row['created_at_epoch_ms']! as int,
);
