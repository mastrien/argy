//! Tempo ouvido trocado com o celular. Cada aparelho é dono das próprias
//! contagens (`listening_daily`); as do outro ficam em `listening_peer` e só as
//! telas somam as duas, para nada ser contado duas vezes.

use rusqlite::{params, Connection};
use serde::{Deserialize, Serialize};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::listening_repository::{is_day_key, map_listening_row, ListeningRecord};
use crate::package_manifest::{MAX_ID_UNITS, MAX_TEXT_UNITS};

/// Os dias mais recentes que cada aparelho manda; o celular usa o mesmo limite.
pub const MAX_LISTENING_RECORDS: usize = 20_000;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncListening {
    /// Identifica o celular que manda.
    pub device_id: String,
    /// Todo o histórico dele: substitui o que o PC guardava.
    pub records: Vec<ListeningRecord>,
}

#[derive(Debug, Clone, Serialize)]
pub struct SyncListeningReply {
    /// O histórico deste PC.
    pub records: Vec<ListeningRecord>,
}

fn is_within(text: &str, max_units: usize) -> bool {
    text.encode_utf16().count() <= max_units
}

fn validate(listening: &SyncListening) -> ArgyResult<()> {
    let is_valid_id = |id: &str| !id.is_empty() && is_within(id, MAX_ID_UNITS);
    let is_valid_record = |record: &ListeningRecord| {
        is_day_key(&record.day)
            && is_valid_id(&record.media_id)
            && is_within(&record.title, MAX_TEXT_UNITS)
            && is_within(&record.author, MAX_TEXT_UNITS)
    };
    let is_valid = is_valid_id(&listening.device_id)
        && listening.records.len() <= MAX_LISTENING_RECORDS
        && listening.records.iter().all(is_valid_record);
    if !is_valid {
        return Err(ArgyError::InvalidInput(
            "As escutas vieram inválidas.".to_string(),
        ));
    }
    Ok(())
}

fn replace_peer_records(conn: &Connection, listening: &SyncListening) -> ArgyResult<()> {
    conn.execute(
        "DELETE FROM listening_peer WHERE peer_id = ?1",
        params![listening.device_id],
    )?;
    let mut insert = conn.prepare(
        "INSERT OR REPLACE INTO listening_peer
             (peer_id, day, media_id, title, author, source_provider, category, listened_ms)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
    )?;
    for record in &listening.records {
        insert.execute(params![
            listening.device_id,
            record.day,
            record.media_id,
            record.title,
            record.author,
            record.source_provider.as_str(),
            record.category.as_str(),
            i64::try_from(record.listened_ms).unwrap_or(i64::MAX)
        ])?;
    }
    Ok(())
}

fn own_records(conn: &Connection) -> ArgyResult<Vec<ListeningRecord>> {
    let mut stmt = conn.prepare(
        "SELECT day, media_id, title, author, source_provider, category, listened_ms
         FROM listening_daily ORDER BY day DESC, media_id LIMIT ?1",
    )?;
    let limit = i64::try_from(MAX_LISTENING_RECORDS).unwrap_or(i64::MAX);
    let rows = stmt.query_map(params![limit], map_listening_row)?;
    Ok(rows.collect::<Result<_, _>>()?)
}

impl LibraryDatabase {
    pub fn exchange_listening(&self, listening: &SyncListening) -> ArgyResult<SyncListeningReply> {
        validate(listening)?;
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
            replace_peer_records(&transaction, listening)?;
            let records = own_records(&transaction)?;
            transaction.commit()?;
            Ok(SyncListeningReply { records })
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::{SyncListening, MAX_LISTENING_RECORDS};
    use crate::library_repository::LibraryDatabase;
    use crate::listening_repository::ListeningRecord;
    use crate::media_domain::{MediaCategory, MediaSourceProvider};

    fn record(day: &str, media_id: &str, listened_ms: u64) -> ListeningRecord {
        ListeningRecord {
            day: day.into(),
            media_id: media_id.into(),
            title: "T".into(),
            author: "A".into(),
            source_provider: MediaSourceProvider::Youtube,
            category: MediaCategory::Music,
            listened_ms,
        }
    }

    fn from_phone(device_id: &str, records: Vec<ListeningRecord>) -> SyncListening {
        SyncListening {
            device_id: device_id.into(),
            records,
        }
    }

    fn database() -> LibraryDatabase {
        LibraryDatabase::open_in_memory(Path::new("out")).expect("db")
    }

    fn total(db: &LibraryDatabase) -> u64 {
        let records = db.list_listening_time(None).expect("list");
        records.iter().map(|record| record.listened_ms).sum()
    }

    #[test]
    fn sums_both_devices_without_counting_twice() {
        let db = database();
        db.add_listening_time(&record("2026-12-01", "m1", 100))
            .expect("own");
        let sent = from_phone("cel", vec![record("2026-12-01", "m1", 40)]);

        let first = db.exchange_listening(&sent).expect("first");
        db.exchange_listening(&sent).expect("again");

        assert_eq!(total(&db), 140);
        assert_eq!(first.records, vec![record("2026-12-01", "m1", 100)]);
    }

    #[test]
    fn replaces_only_what_the_same_device_had_sent() {
        let db = database();
        let day = "2026-12-02";
        db.exchange_listening(&from_phone("cel", vec![record(day, "m1", 40)]))
            .expect("cel");
        db.exchange_listening(&from_phone("tablet", vec![record(day, "m1", 7)]))
            .expect("tablet");

        db.exchange_listening(&from_phone("cel", vec![]))
            .expect("cleared");

        assert_eq!(total(&db), 7);
    }

    #[test]
    fn clearing_the_history_also_clears_the_mirror() {
        let db = database();
        db.exchange_listening(&from_phone("cel", vec![record("2026-12-02", "m1", 9)]))
            .expect("cel");

        db.clear_listening_time().expect("clear");

        assert_eq!(total(&db), 0);
    }

    #[test]
    fn refuses_an_invalid_batch_without_touching_the_mirror() {
        let db = database();
        let day = "2026-12-02";
        db.exchange_listening(&from_phone("cel", vec![record(day, "m1", 9)]))
            .expect("cel");
        let too_many = vec![record(day, "m1", 1); MAX_LISTENING_RECORDS + 1];
        let mut long_title = record(day, "m1", 1);
        long_title.title = "x".repeat(501);
        let invalid = [
            from_phone("", vec![]),
            from_phone("cel", vec![record("ontem", "m1", 1)]),
            from_phone("cel", vec![record(day, "", 1)]),
            from_phone("cel", too_many),
            from_phone("cel", vec![long_title]),
        ];

        for batch in invalid {
            assert!(db.exchange_listening(&batch).is_err());
        }
        assert_eq!(total(&db), 9);
    }
}
