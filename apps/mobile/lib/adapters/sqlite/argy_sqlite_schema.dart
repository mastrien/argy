import 'package:sqflite/sqflite.dart';

import '../../domain/settings/app_settings.dart';

const int argySqliteSchemaVersion = 1;

// Espelho de apps/desktop/src-tauri/src/sqlite_schema.rs; mudanças de coluna
// ou tabela precisam acontecer nos dois lados. Exceções declaradas:
// `sync_device` e `peer_transfers` existem só no Mobile.
const List<String> _createStatements = [
  '''
CREATE TABLE IF NOT EXISTS media_items (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  source_url TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  duration_seconds INTEGER NOT NULL,
  category TEXT NOT NULL,
  is_category_manual INTEGER NOT NULL DEFAULT 0,
  audio_format TEXT NOT NULL,
  bitrate_kbps INTEGER NOT NULL,
  file_path TEXT NOT NULL,
  cover_art_path TEXT,
  audio_hash TEXT,
  playback_start_seconds INTEGER NOT NULL DEFAULT 0,
  playback_end_seconds INTEGER,
  last_position_seconds INTEGER NOT NULL DEFAULT 0,
  created_at_epoch_ms INTEGER NOT NULL
)''',
  '''
CREATE INDEX IF NOT EXISTS idx_media_items_category_created
  ON media_items (category, created_at_epoch_ms DESC)''',
  '''
CREATE TABLE IF NOT EXISTS playlists (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  created_at_epoch_ms INTEGER NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS playlist_tracks (
  playlist_id TEXT NOT NULL,
  media_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  PRIMARY KEY (playlist_id, media_id),
  FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
  FOREIGN KEY (media_id) REFERENCES media_items(id) ON DELETE CASCADE
)''',
  '''
CREATE TABLE IF NOT EXISTS app_settings (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  output_directory TEXT NOT NULL,
  default_audio_format TEXT NOT NULL,
  default_bitrate_kbps INTEGER NOT NULL,
  accent_color TEXT NOT NULL DEFAULT 'pink'
)''',
  '''
CREATE TABLE IF NOT EXISTS download_jobs (
  id TEXT PRIMARY KEY,
  source_url TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  audio_format TEXT NOT NULL,
  bitrate_kbps INTEGER NOT NULL,
  manual_category TEXT,
  stage TEXT NOT NULL,
  progress_percent INTEGER NOT NULL DEFAULT 0,
  temp_video_path TEXT,
  temp_video_bytes INTEGER,
  temp_video_deleted INTEGER NOT NULL DEFAULT 0,
  status_message TEXT NOT NULL,
  cancellation_reason TEXT,
  result_media_id TEXT,
  created_at_epoch_ms INTEGER NOT NULL,
  updated_at_epoch_ms INTEGER NOT NULL
)''',
  '''
CREATE INDEX IF NOT EXISTS idx_download_jobs_created
  ON download_jobs (created_at_epoch_ms DESC)''',
  // Sem chave estrangeira: o histórico sobrevive à exclusão da mídia.
  '''
CREATE TABLE IF NOT EXISTS listening_daily (
  day TEXT NOT NULL,
  media_id TEXT NOT NULL,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  category TEXT NOT NULL,
  listened_ms INTEGER NOT NULL,
  PRIMARY KEY (day, media_id)
)''',
  // O tempo ouvido no outro aparelho; só as telas somam os dois.
  '''
CREATE TABLE IF NOT EXISTS listening_peer (
  peer_id TEXT NOT NULL,
  day TEXT NOT NULL,
  media_id TEXT NOT NULL,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  category TEXT NOT NULL,
  listened_ms INTEGER NOT NULL,
  PRIMARY KEY (peer_id, day, media_id)
)''',
  // Só no Mobile: o histórico dos downloads vindos do computador.
  '''
CREATE TABLE IF NOT EXISTS peer_transfers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  media_id TEXT NOT NULL,
  title TEXT NOT NULL,
  started_at_epoch_ms INTEGER NOT NULL,
  status TEXT NOT NULL,
  message TEXT
)''',
  // Só no Mobile. Fica no banco para o backup levar junto do histórico: um
  // identificador novo sobre um histórico restaurado o contaria duas vezes.
  '''
CREATE TABLE IF NOT EXISTS sync_device (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  device_id TEXT NOT NULL
)''',
  // Só no Mobile por enquanto (sem chave estrangeira: o histórico sobrevive à
  // exclusão da mídia). Quando o Desktop ganhar recomendação, espelhar lá.
  '''
CREATE TABLE IF NOT EXISTS playback_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  occurred_at_epoch_ms INTEGER NOT NULL,
  local_hour INTEGER NOT NULL,
  local_weekday INTEGER NOT NULL,
  event_type TEXT NOT NULL,
  media_id TEXT NOT NULL,
  title TEXT NOT NULL,
  author TEXT NOT NULL,
  source_provider TEXT NOT NULL,
  category TEXT NOT NULL,
  duration_seconds INTEGER NOT NULL,
  position_seconds INTEGER NOT NULL,
  listened_ms INTEGER NOT NULL DEFAULT 0,
  completion_ratio REAL NOT NULL DEFAULT 0,
  shuffle_enabled INTEGER NOT NULL DEFAULT 0,
  playlist_id TEXT,
  playlist_name TEXT,
  previous_media_id TEXT
)''',
  '''
CREATE INDEX IF NOT EXISTS idx_playback_events_occurred
  ON playback_events (occurred_at_epoch_ms DESC)''',
  '''
CREATE INDEX IF NOT EXISTS idx_playback_events_media_occurred
  ON playback_events (media_id, occurred_at_epoch_ms DESC)''',
  '''
CREATE TABLE IF NOT EXISTS download_job_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  job_id TEXT NOT NULL,
  stage TEXT NOT NULL,
  message TEXT NOT NULL,
  created_at_epoch_ms INTEGER NOT NULL,
  FOREIGN KEY (job_id) REFERENCES download_jobs(id) ON DELETE CASCADE
)''',
];

/// Idempotente: pode rodar em toda abertura, inclusive sobre um banco antigo.
Future<void> initializeArgySqliteSchema(DatabaseExecutor db) async {
  for (final statement in _createStatements) {
    await db.execute(statement);
  }
  await _ensureAccentColorColumn(db);
  await _ensureAudioHashColumn(db);
  await _ensurePlaybackPaddingColumns(db);
  await db.execute(
    'CREATE INDEX IF NOT EXISTS idx_media_items_audio_hash '
    'ON media_items (audio_hash)',
  );
  await db.insert('app_settings', {
    'id': 1,
    'output_directory': defaultAndroidOutputDirectory,
    'default_audio_format': 'mp3',
    'default_bitrate_kbps': 320,
    'accent_color': 'pink',
  }, conflictAlgorithm: ConflictAlgorithm.ignore);
}

Future<void> _ensureAccentColorColumn(DatabaseExecutor db) async {
  final columns = await db.rawQuery('PRAGMA table_info(app_settings)');
  if (columns.any((column) => column['name'] == 'accent_color')) return;
  await db.execute(
    "ALTER TABLE app_settings ADD COLUMN accent_color TEXT NOT NULL DEFAULT 'pink'",
  );
}

Future<void> _ensureAudioHashColumn(DatabaseExecutor db) async {
  final columns = await db.rawQuery('PRAGMA table_info(media_items)');
  if (columns.any((column) => column['name'] == 'audio_hash')) return;
  await db.execute('ALTER TABLE media_items ADD COLUMN audio_hash TEXT');
}

Future<void> _ensurePlaybackPaddingColumns(DatabaseExecutor db) async {
  final columns = await db.rawQuery('PRAGMA table_info(media_items)');
  final names = {for (final column in columns) column['name']};
  if (!names.contains('playback_start_seconds')) {
    await db.execute(
      'ALTER TABLE media_items '
      'ADD COLUMN playback_start_seconds INTEGER NOT NULL DEFAULT 0',
    );
  }
  if (!names.contains('playback_end_seconds')) {
    await db.execute(
      'ALTER TABLE media_items ADD COLUMN playback_end_seconds INTEGER',
    );
  }
}
