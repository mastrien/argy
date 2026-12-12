//! Eventos de interação de reprodução. Sem chave estrangeira: o histórico
//! sobrevive à exclusão da mídia.

use rusqlite::params;
use serde::{Deserialize, Serialize};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{MediaCategory, MediaSourceProvider};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlaybackEventType {
    UserStarted,
    QueuedPlayNext,
    QueuedEnd,
    AutoAdvanced,
    SkippedNext,
    SkippedPrevious,
    SwitchedTrack,
    RemovedFromQueue,
    Completed,
}

impl PlaybackEventType {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::UserStarted => "user_started",
            Self::QueuedPlayNext => "queued_play_next",
            Self::QueuedEnd => "queued_end",
            Self::AutoAdvanced => "auto_advanced",
            Self::SkippedNext => "skipped_next",
            Self::SkippedPrevious => "skipped_previous",
            Self::SwitchedTrack => "switched_track",
            Self::RemovedFromQueue => "removed_from_queue",
            Self::Completed => "completed",
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlaybackEventRecord {
    pub occurred_at_epoch_ms: i64,
    pub local_hour: u8,
    pub local_weekday: u8,
    pub event_type: PlaybackEventType,
    pub media_id: String,
    pub title: String,
    pub author: String,
    pub source_provider: MediaSourceProvider,
    pub category: MediaCategory,
    pub duration_seconds: u64,
    pub position_seconds: u64,
    pub listened_ms: u64,
    pub completion_ratio: f64,
    pub shuffle_enabled: bool,
    pub playlist_id: Option<String>,
    pub playlist_name: Option<String>,
    pub previous_media_id: Option<String>,
}

impl LibraryDatabase {
    pub fn record_playback_event(&self, event: &PlaybackEventRecord) -> ArgyResult<()> {
        let is_valid = !event.media_id.is_empty()
            && event.local_hour < 24
            && (1..=7).contains(&event.local_weekday);
        if !is_valid {
            return Err(ArgyError::InvalidInput(
                "Evento de reprodução inválido.".to_string(),
            ));
        }
        let number = |value: u64| i64::try_from(value).unwrap_or(i64::MAX);
        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO playback_events (
                     occurred_at_epoch_ms, local_hour, local_weekday, event_type, media_id,
                     title, author, source_provider, category, duration_seconds,
                     position_seconds, listened_ms, completion_ratio, shuffle_enabled,
                     playlist_id, playlist_name, previous_media_id
                 ) VALUES (
                     ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16, ?17
                 )",
                params![
                    event.occurred_at_epoch_ms,
                    event.local_hour,
                    event.local_weekday,
                    event.event_type.as_str(),
                    event.media_id,
                    event.title,
                    event.author,
                    event.source_provider.as_str(),
                    event.category.as_str(),
                    number(event.duration_seconds),
                    number(event.position_seconds),
                    number(event.listened_ms),
                    event.completion_ratio.clamp(0.0, 1.0),
                    event.shuffle_enabled,
                    event.playlist_id,
                    event.playlist_name,
                    event.previous_media_id
                ],
            )?;
            Ok(())
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::PlaybackEventRecord;
    use crate::library_repository::LibraryDatabase;

    fn event(event_type: &str) -> PlaybackEventRecord {
        let json = format!(
            r#"{{"occurredAtEpochMs":10,"localHour":21,"localWeekday":7,
            "eventType":"{event_type}","mediaId":"m1","title":"T","author":"A",
            "sourceProvider":"google-drive","category":"podcast","durationSeconds":100,
            "positionSeconds":25,"listenedMs":2000,"completionRatio":3.5,
            "shuffleEnabled":true,"playlistId":null,"playlistName":"Treino",
            "previousMediaId":null}}"#
        );
        serde_json::from_str(&json).expect("event payload")
    }

    #[test]
    fn stores_every_event_type_as_sent_by_the_interface() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        let types = [
            "user_started",
            "queued_play_next",
            "queued_end",
            "auto_advanced",
            "skipped_next",
            "skipped_previous",
            "switched_track",
            "removed_from_queue",
            "completed",
        ];

        for event_type in types {
            db.record_playback_event(&event(event_type))
                .expect("record");
        }

        let stored: Vec<(String, String, f64, i64)> = db
            .with_connection(|conn| {
                let mut stmt = conn.prepare(
                    "SELECT event_type, source_provider, completion_ratio, shuffle_enabled
                     FROM playback_events ORDER BY id",
                )?;
                let rows = stmt.query_map([], |row| {
                    Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?))
                })?;
                Ok(rows.collect::<Result<_, _>>()?)
            })
            .expect("rows");
        let names: Vec<&str> = stored.iter().map(|row| row.0.as_str()).collect();
        assert_eq!(names, types);
        assert_eq!(
            (stored[0].1.as_str(), stored[0].2, stored[0].3),
            ("google-drive", 1.0, 1)
        );
    }

    #[test]
    fn keeps_each_text_in_its_own_column() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        let mut sent = event("completed");
        sent.playlist_id = Some("pl-9".into());
        sent.previous_media_id = Some("m0".into());

        db.record_playback_event(&sent).expect("record");

        let stored: String = db
            .with_connection(|conn| {
                Ok(conn.query_row(
                    "SELECT media_id || '|' || title || '|' || author || '|' || category
                         || '|' || playlist_id || '|' || playlist_name
                         || '|' || previous_media_id || '|' || position_seconds
                         || '|' || listened_ms || '|' || local_weekday
                     FROM playback_events",
                    [],
                    |row| row.get(0),
                )?)
            })
            .expect("row");
        assert_eq!(stored, "m1|T|A|podcast|pl-9|Treino|m0|25|2000|7");
    }

    #[test]
    fn rejects_an_impossible_hour() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        let mut bad = event("completed");
        bad.local_hour = 24;

        assert!(db.record_playback_event(&bad).is_err());
    }
}
