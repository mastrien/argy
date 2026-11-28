use rusqlite::params;

use crate::error::ArgyResult;
use crate::library_repository::{query_media_item_by_id, LibraryDatabase};
use crate::media_domain::MediaItem;

pub fn clamp_playback_position_seconds(position_seconds: u64, duration_seconds: u64) -> u64 {
    if duration_seconds == 0 {
        return position_seconds;
    }
    position_seconds.min(duration_seconds)
}

impl LibraryDatabase {
    pub fn update_media_playback_position(
        &self,
        media_id: &str,
        position_seconds: u64,
    ) -> ArgyResult<MediaItem> {
        self.with_connection(|conn| {
            let existing = query_media_item_by_id(conn, media_id)?;
            let clamped_position =
                clamp_playback_position_seconds(position_seconds, existing.duration_seconds);

            conn.execute(
                "UPDATE media_items SET last_position_seconds = ?1 WHERE id = ?2",
                params![
                    i64::try_from(clamped_position).unwrap_or(i64::MAX),
                    media_id
                ],
            )?;

            query_media_item_by_id(conn, media_id)
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use crate::error::ArgyError;
    use crate::library_repository::LibraryDatabase;
    use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};

    use super::clamp_playback_position_seconds;

    fn sample_podcast(id: &str, duration_seconds: u64) -> NewMediaItemRecord {
        NewMediaItemRecord {
            id: id.to_string(),
            title: "Podcast Teste".to_string(),
            author: "Canal Argy".to_string(),
            source_url: format!("https://www.youtube.com/watch?v={id}"),
            source_provider: MediaSourceProvider::Youtube,
            duration_seconds,
            manual_category: None,
            audio_format: AudioOutputFormat::Opus,
            bitrate_kbps: 160,
            file_path: format!("C:/Argy/{id}.opus"),
            cover_art_path: None,
            created_at_epoch_ms: 1_700_000_000_000,
        }
    }

    #[test]
    fn clamps_position_against_known_duration() {
        assert_eq!(clamp_playback_position_seconds(500, 1_800), 500);
        assert_eq!(clamp_playback_position_seconds(2_400, 1_800), 1_800);
        assert_eq!(clamp_playback_position_seconds(120, 0), 120);
    }

    #[test]
    fn persists_and_clamps_last_position_seconds_in_sqlite() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy")).expect("open db");
        db.insert_media_item(sample_podcast("pod-1", 1_900))
            .expect("insert podcast");

        let resumed = db
            .update_media_playback_position("pod-1", 745)
            .expect("save position");
        assert_eq!(resumed.last_position_seconds, 745);

        let clamped = db
            .update_media_playback_position("pod-1", 5_000)
            .expect("clamp position");
        assert_eq!(clamped.last_position_seconds, 1_900);
    }

    #[test]
    fn returns_not_found_for_missing_media_id() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy")).expect("open db");
        let error = db
            .update_media_playback_position("missing-id", 60)
            .expect_err("must fail for missing item");
        assert!(matches!(error, ArgyError::NotFound(_)));
    }
}
