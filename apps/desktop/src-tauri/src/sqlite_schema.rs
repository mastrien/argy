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
}
