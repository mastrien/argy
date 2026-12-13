use rusqlite::{params, Connection};

use crate::error::ArgyResult;

pub fn ensure_app_settings_accent_color_column(conn: &Connection) -> ArgyResult<()> {
    let mut stmt = conn.prepare("PRAGMA table_info(app_settings)")?;
    let mut rows = stmt.query([])?;
    let mut has_accent_color = false;
    while let Some(row) = rows.next()? {
        let name: String = row.get(1)?;
        if name == "accent_color" {
            has_accent_color = true;
            break;
        }
    }
    if !has_accent_color {
        conn.execute(
            "ALTER TABLE app_settings ADD COLUMN accent_color TEXT NOT NULL DEFAULT 'pink'",
            [],
        )?;
    }
    Ok(())
}

pub fn ensure_media_items_audio_hash_column(conn: &Connection) -> ArgyResult<()> {
    let mut stmt = conn.prepare("PRAGMA table_info(media_items)")?;
    let mut rows = stmt.query([])?;
    let mut has_audio_hash = false;
    while let Some(row) = rows.next()? {
        let name: String = row.get(1)?;
        if name == "audio_hash" {
            has_audio_hash = true;
            break;
        }
    }
    if !has_audio_hash {
        conn.execute("ALTER TABLE media_items ADD COLUMN audio_hash TEXT", [])?;
    }
    Ok(())
}

pub fn ensure_media_items_playback_padding_columns(conn: &Connection) -> ArgyResult<()> {
    let mut stmt = conn.prepare("PRAGMA table_info(media_items)")?;
    let mut rows = stmt.query([])?;
    let mut has_start = false;
    let mut has_end = false;
    while let Some(row) = rows.next()? {
        let name: String = row.get(1)?;
        if name == "playback_start_seconds" {
            has_start = true;
        } else if name == "playback_end_seconds" {
            has_end = true;
        }
    }
    if !has_start {
        conn.execute(
            "ALTER TABLE media_items ADD COLUMN playback_start_seconds INTEGER NOT NULL DEFAULT 0",
            [],
        )?;
    }
    if !has_end {
        conn.execute(
            "ALTER TABLE media_items ADD COLUMN playback_end_seconds INTEGER",
            [],
        )?;
    }
    Ok(())
}

pub fn initialize_sqlite_schema(
    conn: &Connection,
    default_output_directory: &str,
) -> ArgyResult<()> {
    conn.execute_batch(
        "
        PRAGMA foreign_keys = ON;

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
        );

        CREATE INDEX IF NOT EXISTS idx_media_items_category_created
            ON media_items (category, created_at_epoch_ms DESC);

        CREATE TABLE IF NOT EXISTS playlists (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            created_at_epoch_ms INTEGER NOT NULL
        );

        CREATE TABLE IF NOT EXISTS playlist_tracks (
            playlist_id TEXT NOT NULL,
            media_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            PRIMARY KEY (playlist_id, media_id),
            FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
            FOREIGN KEY (media_id) REFERENCES media_items(id) ON DELETE CASCADE
        );

        CREATE TABLE IF NOT EXISTS app_settings (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            output_directory TEXT NOT NULL,
            default_audio_format TEXT NOT NULL,
            default_bitrate_kbps INTEGER NOT NULL,
            accent_color TEXT NOT NULL DEFAULT 'pink'
        );

        CREATE TABLE IF NOT EXISTS listening_daily (
            day TEXT NOT NULL,
            media_id TEXT NOT NULL,
            title TEXT NOT NULL,
            author TEXT NOT NULL,
            source_provider TEXT NOT NULL,
            category TEXT NOT NULL,
            listened_ms INTEGER NOT NULL,
            PRIMARY KEY (day, media_id)
        );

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
        );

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
        );
        CREATE INDEX IF NOT EXISTS idx_playback_events_occurred
            ON playback_events (occurred_at_epoch_ms DESC);
        CREATE INDEX IF NOT EXISTS idx_playback_events_media_occurred
            ON playback_events (media_id, occurred_at_epoch_ms DESC);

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
        );

        CREATE INDEX IF NOT EXISTS idx_download_jobs_created
            ON download_jobs (created_at_epoch_ms DESC);

        CREATE TABLE IF NOT EXISTS download_job_events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            job_id TEXT NOT NULL,
            stage TEXT NOT NULL,
            message TEXT NOT NULL,
            created_at_epoch_ms INTEGER NOT NULL,
            FOREIGN KEY (job_id) REFERENCES download_jobs(id) ON DELETE CASCADE
        );
        ",
    )?;

    ensure_app_settings_accent_color_column(conn)?;
    ensure_media_items_audio_hash_column(conn)?;
    ensure_media_items_playback_padding_columns(conn)?;
    crate::sync_repository::ensure_sync_schema(conn)?;
    crate::sync_requests::ensure_request_schema(conn)?;
    conn.execute(
        "CREATE INDEX IF NOT EXISTS idx_media_items_audio_hash ON media_items (audio_hash)",
        [],
    )?;

    conn.execute(
        "INSERT OR IGNORE INTO app_settings (id, output_directory, default_audio_format, default_bitrate_kbps, accent_color)
         VALUES (1, ?1, 'mp3', 320, 'pink')",
        params![default_output_directory],
    )?;

    Ok(())
}

#[cfg(test)]
mod tests {
    use rusqlite::Connection;

    use super::initialize_sqlite_schema;

    #[test]
    fn migrates_existing_four_column_app_settings_table_to_include_pink_accent() {
        let conn = Connection::open_in_memory().expect("open sqlite");
        conn.execute_batch(
            "CREATE TABLE app_settings (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                output_directory TEXT NOT NULL,
                default_audio_format TEXT NOT NULL,
                default_bitrate_kbps INTEGER NOT NULL
            );
            INSERT INTO app_settings (id, output_directory, default_audio_format, default_bitrate_kbps)
            VALUES (1, 'D:/ArgyAudio', 'flac', 320);",
        )
        .expect("seed legacy app_settings");

        initialize_sqlite_schema(&conn, "C:/Default").expect("migrate schema");

        let (dir, fmt, accent): (String, String, String) = conn
            .query_row(
                "SELECT output_directory, default_audio_format, accent_color FROM app_settings WHERE id = 1",
                [],
                |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
            )
            .expect("query migrated row");

        assert_eq!(dir, "D:/ArgyAudio");
        assert_eq!(fmt, "flac");
        assert_eq!(accent, "pink");
    }

    #[test]
    fn migrates_legacy_media_items_table_to_include_audio_hash_and_index() {
        let conn = Connection::open_in_memory().expect("open sqlite");
        conn.execute_batch(
            "CREATE TABLE media_items (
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
                last_position_seconds INTEGER NOT NULL DEFAULT 0,
                created_at_epoch_ms INTEGER NOT NULL
            );
            INSERT INTO media_items (
                id, title, author, source_url, source_provider,
                duration_seconds, category, is_category_manual,
                audio_format, bitrate_kbps, file_path, cover_art_path,
                last_position_seconds, created_at_epoch_ms
            ) VALUES (
                'm1', 'Faixa', 'Autor', 'https://youtu.be/1', 'youtube',
                180, 'music', 0, 'mp3', 320, 'D:/m1.mp3', NULL, 0, 1
            );",
        )
        .expect("seed legacy media_items");

        initialize_sqlite_schema(&conn, "C:/Default").expect("migrate schema");
        initialize_sqlite_schema(&conn, "C:/Default").expect("idempotent re-run");

        let (id, audio_hash): (String, Option<String>) = conn
            .query_row(
                "SELECT id, audio_hash FROM media_items WHERE id = 'm1'",
                [],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .expect("query migrated media row");
        assert_eq!(id, "m1");
        assert_eq!(audio_hash, None);

        let index_exists: i64 = conn
            .query_row(
                "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND name = 'idx_media_items_audio_hash'",
                [],
                |row| row.get(0),
            )
            .expect("query audio hash index");
        assert_eq!(index_exists, 1);
    }

    #[test]
    fn migrates_legacy_media_items_table_to_include_playback_padding_columns() {
        let conn = Connection::open_in_memory().expect("open sqlite");
        conn.execute_batch(
            "CREATE TABLE media_items (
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
                last_position_seconds INTEGER NOT NULL DEFAULT 0,
                created_at_epoch_ms INTEGER NOT NULL
            );
            INSERT INTO media_items (
                id, title, author, source_url, source_provider,
                duration_seconds, category, is_category_manual,
                audio_format, bitrate_kbps, file_path, cover_art_path,
                audio_hash, last_position_seconds, created_at_epoch_ms
            ) VALUES (
                'm1', 'Faixa', 'Autor', 'https://youtu.be/1', 'youtube',
                180, 'music', 0, 'mp3', 320, 'D:/m1.mp3', NULL, NULL, 0, 1
            );",
        )
        .expect("seed legacy media_items");

        initialize_sqlite_schema(&conn, "C:/Default").expect("migrate schema");
        initialize_sqlite_schema(&conn, "C:/Default").expect("idempotent re-run");

        let (start, end): (i64, Option<i64>) = conn
            .query_row(
                "SELECT playback_start_seconds, playback_end_seconds FROM media_items WHERE id = 'm1'",
                [],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .expect("query migrated padding columns");
        assert_eq!(start, 0);
        assert_eq!(end, None);
    }
}
