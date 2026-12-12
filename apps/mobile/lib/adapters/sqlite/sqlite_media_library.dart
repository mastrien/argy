import 'package:sqflite/sqflite.dart';

import '../../domain/argy_error.dart';
import '../../domain/media/audio_output_format.dart';
import '../../domain/media/media_category.dart';
import '../../domain/media/media_item.dart';
import '../../domain/media/media_playback_padding.dart';
import '../../domain/playback/podcast_playback.dart';
import '../../services/media_library_port.dart';
import 'sqlite_failure_translation.dart';
import 'sqlite_media_row_mapping.dart';

final class SqliteMediaLibrary implements MediaLibraryPort {
  const SqliteMediaLibrary(this._database);

  final Database _database;

  @override
  Future<MediaItem> insertMediaItem(NewMediaItemRecord record) {
    final title = record.title.trim();
    if (title.isEmpty) {
      throw const ArgyInvalidInputError('Título do áudio não pode ser vazio.');
    }
    validateAudioBitrateKbps(record.bitrateKbps);
    final manual = record.manualCategory;
    final category =
        manual ?? classifyMediaCategoryByDuration(record.durationSeconds);
    return guardSqliteOperation('Falha ao salvar o áudio', () async {
      await _database.insert('media_items', {
        'id': record.id,
        'title': title,
        'author': record.author.trim(),
        'source_url': record.sourceUrl.trim(),
        'source_provider': record.sourceProvider.storedValue,
        'duration_seconds': record.durationSeconds,
        'category': category.name,
        'is_category_manual': manual == null ? 0 : 1,
        'audio_format': record.audioFormat.name,
        'bitrate_kbps': record.bitrateKbps,
        'file_path': record.filePath,
        'cover_art_path': record.coverArtPath,
        'audio_hash': record.audioHash,
        'playback_start_seconds': record.playbackStartSeconds,
        'playback_end_seconds': record.playbackEndSeconds,
        'last_position_seconds': 0,
        'created_at_epoch_ms': record.createdAtEpochMs,
      });
      return _requireById(record.id);
    });
  }

  @override
  Future<MediaItem?> findByAudioHash(String audioHash) =>
      guardSqliteOperation('Falha ao consultar hash do áudio', () async {
        final rows = await _database.query(
          'media_items',
          columns: mediaItemColumns.split(', '),
          where: "audio_hash = ? AND file_path != ''",
          whereArgs: [audioHash],
          orderBy: 'created_at_epoch_ms ASC, id ASC',
          limit: 1,
        );
        if (rows.isEmpty) return null;
        return mapMediaItemRow(rows.single);
      });

  @override
  Future<bool> fillEmptyEntry(String mediaId, NewMediaItemRecord record) =>
      guardSqliteOperation('Falha ao guardar o áudio da faixa', () async {
        final affected = await _database.update(
          'media_items',
          {
            'file_path': record.filePath,
            'cover_art_path': record.coverArtPath,
            'audio_format': record.audioFormat.name,
            'bitrate_kbps': record.bitrateKbps,
            'duration_seconds': record.durationSeconds,
            'audio_hash': record.audioHash,
            if (record.manualCategory case final category?) ...{
              'category': category.name,
              'is_category_manual': 1,
            },
          },
          where: "id = ? AND file_path = ''",
          whereArgs: [mediaId],
        );
        return affected > 0;
      });

  @override
  Future<void> emptyEntry(String mediaId) =>
      guardSqliteOperation('Falha ao esvaziar a faixa', () async {
        await _database.update(
          'media_items',
          {'file_path': '', 'cover_art_path': null},
          where: 'id = ?',
          whereArgs: [mediaId],
        );
      });

  @override
  Future<MediaItem> updateAudioHash(String mediaId, String audioHash) =>
      guardSqliteOperation('Falha ao gravar hash do áudio', () async {
        final affected = await _database.update(
          'media_items',
          {'audio_hash': audioHash},
          where: 'id = ?',
          whereArgs: [mediaId],
        );
        if (affected == 0) throw _notFound(mediaId);
        return _requireById(mediaId);
      });

  @override
  Future<List<MediaItem>> listMediaItems(MediaLibraryFilter filter) {
    final search = filter.searchQuery?.trim().toLowerCase() ?? '';
    final where = <String>[];
    final args = <Object>[];
    if (filter.category case final category?) {
      where.add('category = ?');
      args.add(category.name);
    }
    if (search.isNotEmpty) {
      where.add(
        "(lower(title) LIKE ? ESCAPE '\\' OR lower(author) LIKE ? ESCAPE '\\')",
      );
      final pattern = '%${_escapeLikePattern(search)}%';
      args.addAll([pattern, pattern]);
    }
    return guardSqliteOperation('Falha ao listar a biblioteca', () async {
      final rows = await _database.query(
        'media_items',
        columns: mediaItemColumns.split(', '),
        where: where.isEmpty ? null : where.join(' AND '),
        whereArgs: args,
        orderBy: 'created_at_epoch_ms DESC, id ASC',
      );
      return rows.map(mapMediaItemRow).toList(growable: false);
    });
  }

  @override
  Future<MediaItem> updateMediaCategory(
    String mediaId,
    MediaCategory category,
  ) => guardSqliteOperation('Falha ao reclassificar o áudio', () async {
    final affected = await _database.update(
      'media_items',
      {'category': category.name, 'is_category_manual': 1},
      where: 'id = ?',
      whereArgs: [mediaId],
    );
    if (affected == 0) throw _notFound(mediaId);
    return _requireById(mediaId);
  });

  @override
  Future<MediaItem> updateMediaMetadata(
    String mediaId, {
    required String title,
    required String author,
    MediaPlaybackPadding? playbackPadding,
  }) => guardSqliteOperation('Falha ao salvar as informações', () async {
    final existing = await _requireById(mediaId);
    final values = <String, Object?>{'title': title, 'author': author};
    if (playbackPadding != null) {
      final validated = validateMediaPlaybackPadding(
        startSeconds: playbackPadding.startSeconds,
        endSeconds: playbackPadding.endSeconds,
        durationSeconds: existing.durationSeconds,
      );
      values['playback_start_seconds'] = validated.startSeconds;
      values['playback_end_seconds'] = validated.endSeconds;
    }
    final affected = await _database.update(
      'media_items',
      values,
      where: 'id = ?',
      whereArgs: [mediaId],
    );
    if (affected == 0) throw _notFound(mediaId);
    return _requireById(mediaId);
  });

  @override
  Future<void> deleteMediaItem(String mediaId) =>
      guardSqliteOperation('Falha ao excluir o áudio', () async {
        final affected = await _database.delete(
          'media_items',
          where: 'id = ?',
          whereArgs: [mediaId],
        );
        if (affected == 0) throw _notFound(mediaId);
      });

  @override
  Future<MediaItem> updatePlaybackPosition(
    String mediaId,
    int positionSeconds,
  ) => guardSqliteOperation('Falha ao salvar a posição', () async {
    final existing = await _requireById(mediaId);
    await _database.update(
      'media_items',
      {
        'last_position_seconds': clampPlaybackPositionSeconds(
          positionSeconds,
          existing.durationSeconds,
        ),
      },
      where: 'id = ?',
      whereArgs: [mediaId],
    );
    return _requireById(mediaId);
  });

  Future<MediaItem> _requireById(String mediaId) async {
    final rows = await _database.query(
      'media_items',
      where: 'id = ?',
      whereArgs: [mediaId],
    );
    if (rows.isEmpty) throw _notFound(mediaId);
    return mapMediaItemRow(rows.single);
  }

  ArgyNotFoundError _notFound(String mediaId) =>
      ArgyNotFoundError("Áudio '$mediaId' não encontrado.");
}

// `%` e `_` digitados pelo usuário não podem virar curingas do LIKE.
String _escapeLikePattern(String raw) =>
    raw.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
