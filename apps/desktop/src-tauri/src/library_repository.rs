use std::path::Path;
use std::sync::Mutex;

use rusqlite::{params, Connection, Row};

use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::{
    classify_media_category_by_duration, validate_audio_bitrate_kbps, AccentColor,
    AudioOutputFormat, DesktopAppSettings, MediaCategory, MediaItem, MediaLibraryFilter,
    MediaSourceProvider, NewMediaItemRecord, UpdateAppSettingsInput,
};
use crate::sqlite_schema::initialize_sqlite_schema;

pub struct LibraryDatabase {
    conn: Mutex<Connection>,
}

impl LibraryDatabase {
    pub fn open(db_path: &Path, default_output_dir: &Path) -> ArgyResult<Self> {
        if let Some(parent) = db_path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        std::fs::create_dir_all(default_output_dir)?;
        let conn = Connection::open(db_path)?;
        initialize_sqlite_schema(&conn, &default_output_dir.to_string_lossy())?;
        Ok(Self {
            conn: Mutex::new(conn),
        })
    }

    pub fn open_in_memory(default_output_dir: &Path) -> ArgyResult<Self> {
        let conn = Connection::open_in_memory()?;
        initialize_sqlite_schema(&conn, &default_output_dir.to_string_lossy())?;
        Ok(Self {
            conn: Mutex::new(conn),
        })
    }

    pub fn with_connection<T>(
        &self,
        operation: impl FnOnce(&Connection) -> ArgyResult<T>,
    ) -> ArgyResult<T> {
        let guard = self
            .conn
            .lock()
            .map_err(|_| ArgyError::Internal("Conexão SQLite indisponível.".to_string()))?;
        operation(&guard)
    }

    pub fn insert_media_item(&self, record: NewMediaItemRecord) -> ArgyResult<MediaItem> {
        let title = record.title.trim().to_string();
        if title.is_empty() {
            return Err(ArgyError::InvalidInput(
                "Título do áudio não pode ser vazio.".to_string(),
            ));
        }
        validate_audio_bitrate_kbps(record.bitrate_kbps)?;

        let (category, is_manual) = match record.manual_category {
            Some(explicit) => (explicit, true),
            None => (
                classify_media_category_by_duration(record.duration_seconds),
                false,
            ),
        };

        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO media_items (
                    id, title, author, source_url, source_provider, duration_seconds,
                    category, is_category_manual, audio_format, bitrate_kbps,
                    file_path, cover_art_path, last_position_seconds, created_at_epoch_ms
                ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, 0, ?13)",
                params![
                    record.id,
                    title,
                    record.author.trim(),
                    record.source_url.trim(),
                    record.source_provider.as_str(),
                    i64::try_from(record.duration_seconds).unwrap_or(i64::MAX),
                    category.as_str(),
                    i64::from(u8::from(is_manual)),
                    record.audio_format.as_str(),
                    i64::from(record.bitrate_kbps),
                    record.file_path,
                    record.cover_art_path,
                    record.created_at_epoch_ms
                ],
            )?;
            query_media_item_by_id(conn, &record.id)
        })
    }

    pub fn list_media_items(&self, filter: MediaLibraryFilter) -> ArgyResult<Vec<MediaItem>> {
        self.with_connection(|conn| {
            let category_filter = filter.category.map(|c| c.as_str().to_string());
            let search_pattern = filter
                .search_query
                .as_deref()
                .map(str::trim)
                .filter(|s| !s.is_empty())
                .map(|s| format!("%{}%", s.to_lowercase()));

            let mut stmt = conn.prepare(
                "SELECT id, title, author, source_url, source_provider, duration_seconds,
                        category, is_category_manual, audio_format, bitrate_kbps,
                        file_path, cover_art_path, last_position_seconds, created_at_epoch_ms, playback_start_seconds, playback_end_seconds
                 FROM media_items
                 WHERE (?1 IS NULL OR category = ?1)
                   AND (?2 IS NULL OR lower(title) LIKE ?2 OR lower(author) LIKE ?2)
                 ORDER BY created_at_epoch_ms DESC, id ASC",
            )?;
            let rows = stmt.query_map(params![category_filter, search_pattern], map_media_row)?;
            let mut items = Vec::new();
            for row in rows {
                items.push(row?);
            }
            Ok(items)
        })
    }

    pub fn update_media_category(
        &self,
        media_id: &str,
        category: MediaCategory,
    ) -> ArgyResult<MediaItem> {
        self.with_connection(|conn| {
            let affected = conn.execute(
                "UPDATE media_items SET category = ?1, is_category_manual = 1 WHERE id = ?2",
                params![category.as_str(), media_id],
            )?;
            if affected == 0 {
                return Err(ArgyError::NotFound(format!(
                    "Áudio '{media_id}' não encontrado."
                )));
            }
            query_media_item_by_id(conn, media_id)
        })
    }

    pub fn get_media_item(&self, media_id: &str) -> ArgyResult<MediaItem> {
        self.with_connection(|conn| query_media_item_by_id(conn, media_id))
    }

    pub fn delete_media_item(&self, media_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            let affected =
                conn.execute("DELETE FROM media_items WHERE id = ?1", params![media_id])?;
            if affected == 0 {
                return Err(ArgyError::NotFound(format!(
                    "Áudio '{media_id}' não encontrado."
                )));
            }
            Ok(())
        })
    }

    pub fn get_app_settings(&self) -> ArgyResult<DesktopAppSettings> {
        self.with_connection(|conn| {
            conn.query_row(
                "SELECT output_directory, default_audio_format, default_bitrate_kbps, accent_color
                 FROM app_settings WHERE id = 1",
                [],
                |row| {
                    let format_raw: String = row.get(1)?;
                    let bitrate_raw: i64 = row.get(2)?;
                    let accent_raw: String = row.get(3)?;
                    Ok((
                        row.get::<_, String>(0)?,
                        format_raw,
                        bitrate_raw,
                        accent_raw,
                    ))
                },
            )
            .map_err(ArgyError::from)
            .and_then(|(output_directory, format_raw, bitrate_raw, accent_raw)| {
                Ok(DesktopAppSettings {
                    output_directory,
                    default_audio_format: AudioOutputFormat::parse_db_value(&format_raw)?,
                    default_bitrate_kbps: u16::try_from(bitrate_raw)
                        .map_err(|_| ArgyError::Database("Bitrate inválido no banco.".into()))?,
                    accent_color: AccentColor::parse_db_value(&accent_raw)?,
                })
            })
        })
    }

    pub fn update_app_settings(
        &self,
        input: UpdateAppSettingsInput,
    ) -> ArgyResult<DesktopAppSettings> {
        let output_dir = input.output_directory.trim().to_string();
        if output_dir.is_empty() {
            return Err(ArgyError::InvalidInput(
                "A pasta de saída não pode estar vazia.".to_string(),
            ));
        }
        validate_audio_bitrate_kbps(input.default_bitrate_kbps)?;

        self.with_connection(|conn| {
            conn.execute(
                "UPDATE app_settings
                 SET output_directory = ?1, default_audio_format = ?2, default_bitrate_kbps = ?3, accent_color = ?4
                 WHERE id = 1",
                params![
                    output_dir,
                    input.default_audio_format.as_str(),
                    i64::from(input.default_bitrate_kbps),
                    input.accent_color.as_str()
                ],
            )?;
            Ok(DesktopAppSettings {
                output_directory: output_dir,
                default_audio_format: input.default_audio_format,
                default_bitrate_kbps: input.default_bitrate_kbps,
                accent_color: input.accent_color,
            })
        })
    }
}

pub(crate) fn query_media_item_by_id(conn: &Connection, media_id: &str) -> ArgyResult<MediaItem> {
    conn.query_row(
        "SELECT id, title, author, source_url, source_provider, duration_seconds,
                category, is_category_manual, audio_format, bitrate_kbps,
                file_path, cover_art_path, last_position_seconds, created_at_epoch_ms, playback_start_seconds, playback_end_seconds
         FROM media_items WHERE id = ?1",
        params![media_id],
        map_media_row,
    )
    .map_err(|err| match err {
        rusqlite::Error::QueryReturnedNoRows => {
            ArgyError::NotFound(format!("Áudio '{media_id}' não encontrado."))
        }
        other => ArgyError::from(other),
    })
}

pub(crate) fn map_media_row(row: &Row<'_>) -> rusqlite::Result<MediaItem> {
    let provider_raw: String = row.get(4)?;
    let duration_raw: i64 = row.get(5)?;
    let category_raw: String = row.get(6)?;
    let manual_raw: i64 = row.get(7)?;
    let format_raw: String = row.get(8)?;
    let bitrate_raw: i64 = row.get(9)?;
    let position_raw: i64 = row.get(12)?;
    let start_raw: i64 = row.get(14)?;
    let end_raw: Option<i64> = row.get(15)?;

    let to_sql_err = |err: ArgyError| {
        rusqlite::Error::FromSqlConversionFailure(0, rusqlite::types::Type::Text, Box::new(err))
    };

    Ok(MediaItem {
        id: row.get(0)?,
        title: row.get(1)?,
        author: row.get(2)?,
        source_url: row.get(3)?,
        source_provider: MediaSourceProvider::parse_db_value(&provider_raw).map_err(to_sql_err)?,
        duration_seconds: u64::try_from(duration_raw.max(0)).unwrap_or(0),
        category: MediaCategory::parse_db_value(&category_raw).map_err(to_sql_err)?,
        is_category_manual: manual_raw != 0,
        audio_format: AudioOutputFormat::parse_db_value(&format_raw).map_err(to_sql_err)?,
        bitrate_kbps: u16::try_from(bitrate_raw.max(0)).unwrap_or(320),
        file_path: row.get(10)?,
        cover_art_path: row.get(11)?,
        last_position_seconds: u64::try_from(position_raw.max(0)).unwrap_or(0),
        created_at_epoch_ms: row.get(13)?,
        playback_start_seconds: u64::try_from(start_raw.max(0)).unwrap_or(0),
        playback_end_seconds: end_raw.and_then(|end| u64::try_from(end).ok()),
    })
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::LibraryDatabase;
    use crate::error::ArgyError;
    use crate::media_domain::{
        AccentColor, AudioOutputFormat, MediaCategory, MediaLibraryFilter, MediaSourceProvider,
        NewMediaItemRecord, UpdateAppSettingsInput,
    };

    fn sample_record(id: &str, title: &str, duration_seconds: u64) -> NewMediaItemRecord {
        NewMediaItemRecord {
            id: id.to_string(),
            title: title.to_string(),
            author: "Canal Argy".to_string(),
            source_url: format!("https://www.youtube.com/watch?v={id}"),
            source_provider: MediaSourceProvider::Youtube,
            duration_seconds,
            manual_category: None,
            audio_format: AudioOutputFormat::Mp3,
            bitrate_kbps: 320,
            file_path: format!("C:/Argy/{id}.mp3"),
            cover_art_path: None,
            created_at_epoch_ms: 1_700_000_000_000,
        }
    }

    #[test]
    fn auto_classifies_at_1200_vs_1201_seconds_and_allows_manual_override() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy"))
            .expect("in-memory sqlite should initialize");

        let music = db
            .insert_media_item(sample_record("m1", "Faixa Limite", 1200))
            .expect("1200s track should insert");
        assert_eq!(music.category, MediaCategory::Music);
        assert!(!music.is_category_manual);

        let podcast = db
            .insert_media_item(sample_record("p1", "Episódio Longo", 1201))
            .expect("1201s episode should insert");
        assert_eq!(podcast.category, MediaCategory::Podcast);
        assert!(!podcast.is_category_manual);

        let updated = db
            .update_media_category("p1", MediaCategory::Music)
            .expect("reclassification should succeed");
        assert_eq!(updated.category, MediaCategory::Music);
        assert!(updated.is_category_manual);
    }

    #[test]
    fn filters_items_by_category_and_search_query() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy"))
            .expect("in-memory sqlite should initialize");
        db.insert_media_item(sample_record("m1", "Synth Night", 210))
            .expect("insert m1");
        db.insert_media_item(sample_record("p1", "Arquitetura Rust", 1800))
            .expect("insert p1");

        let podcasts = db
            .list_media_items(MediaLibraryFilter {
                category: Some(MediaCategory::Podcast),
                search_query: None,
            })
            .expect("list podcasts");
        assert_eq!(podcasts.len(), 1);
        assert_eq!(podcasts[0].id, "p1");

        let searched = db
            .list_media_items(MediaLibraryFilter {
                category: None,
                search_query: Some("synth".to_string()),
            })
            .expect("search synth");
        assert_eq!(searched.len(), 1);
        assert_eq!(searched[0].id, "m1");
    }

    #[test]
    fn rejects_blank_output_directory_and_updates_valid_settings() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy/Audio"))
            .expect("in-memory sqlite should initialize");
        let defaults = db.get_app_settings().expect("read defaults");
        assert_eq!(defaults.default_audio_format, AudioOutputFormat::Mp3);
        assert_eq!(defaults.default_bitrate_kbps, 320);
        assert_eq!(defaults.accent_color, AccentColor::Pink);

        let invalid = db.update_app_settings(UpdateAppSettingsInput {
            output_directory: "   ".to_string(),
            default_audio_format: AudioOutputFormat::Flac,
            default_bitrate_kbps: 320,
            accent_color: AccentColor::Pink,
        });
        assert!(matches!(invalid, Err(ArgyError::InvalidInput(_))));

        let saved = db
            .update_app_settings(UpdateAppSettingsInput {
                output_directory: "D:/Musicas".to_string(),
                default_audio_format: AudioOutputFormat::Opus,
                default_bitrate_kbps: 192,
                accent_color: AccentColor::Purple,
            })
            .expect("save valid settings");
        assert_eq!(saved.output_directory, "D:/Musicas");
        assert_eq!(saved.default_audio_format, AudioOutputFormat::Opus);
        assert_eq!(saved.default_bitrate_kbps, 192);
        assert_eq!(saved.accent_color, AccentColor::Purple);

        let reloaded = db.get_app_settings().expect("reload persisted settings");
        assert_eq!(reloaded, saved);
    }
}
