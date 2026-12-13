//! Tempo ouvido por faixa e dia. Sem chave estrangeira: o histórico sobrevive
//! à exclusão da mídia. A leitura inclui o que o celular ouviu.

use rusqlite::{params, Row};
use serde::{Deserialize, Serialize};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{MediaCategory, MediaSourceProvider};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ListeningRecord {
    pub day: String,
    pub media_id: String,
    pub title: String,
    pub author: String,
    pub source_provider: MediaSourceProvider,
    pub category: MediaCategory,
    pub listened_ms: u64,
}

pub(crate) fn is_day_key(day: &str) -> bool {
    day.len() == 10
        && day.char_indices().all(|(index, ch)| match index {
            4 | 7 => ch == '-',
            _ => ch.is_ascii_digit(),
        })
}

pub(crate) fn map_listening_row(row: &Row<'_>) -> rusqlite::Result<ListeningRecord> {
    let to_sql_err = |err: ArgyError| {
        rusqlite::Error::FromSqlConversionFailure(0, rusqlite::types::Type::Text, Box::new(err))
    };
    let provider: String = row.get(4)?;
    let category: String = row.get(5)?;
    let listened: i64 = row.get(6)?;
    Ok(ListeningRecord {
        day: row.get(0)?,
        media_id: row.get(1)?,
        title: row.get(2)?,
        author: row.get(3)?,
        source_provider: MediaSourceProvider::parse_db_value(&provider).map_err(to_sql_err)?,
        category: MediaCategory::parse_db_value(&category).map_err(to_sql_err)?,
        listened_ms: u64::try_from(listened.max(0)).unwrap_or(0),
    })
}

impl LibraryDatabase {
    /// Soma ao mesmo dia e faixa, guardando os dados mais recentes da mídia.
    pub fn add_listening_time(&self, record: &ListeningRecord) -> ArgyResult<()> {
        if !is_day_key(&record.day) || record.media_id.is_empty() {
            return Err(ArgyError::InvalidInput(
                "Registro de tempo ouvido inválido.".to_string(),
            ));
        }
        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO listening_daily
                     (day, media_id, title, author, source_provider, category, listened_ms)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
                 ON CONFLICT (day, media_id) DO UPDATE SET
                     listened_ms = listened_ms + excluded.listened_ms,
                     title = excluded.title, author = excluded.author,
                     source_provider = excluded.source_provider, category = excluded.category",
                params![
                    record.day,
                    record.media_id,
                    record.title,
                    record.author,
                    record.source_provider.as_str(),
                    record.category.as_str(),
                    i64::try_from(record.listened_ms).unwrap_or(i64::MAX)
                ],
            )?;
            Ok(())
        })
    }

    pub fn list_listening_time(&self, first_day: Option<&str>) -> ArgyResult<Vec<ListeningRecord>> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                "SELECT day, media_id, title, author, source_provider, category, listened_ms
                 FROM (
                     SELECT day, media_id, title, author, source_provider, category,
                            listened_ms FROM listening_daily
                     UNION ALL
                     SELECT day, media_id, title, author, source_provider, category,
                            listened_ms FROM listening_peer
                 )
                 WHERE (?1 IS NULL OR day >= ?1)
                 ORDER BY day ASC, media_id ASC",
            )?;
            let rows = stmt.query_map(params![first_day], map_listening_row)?;
            let mut records = Vec::new();
            for row in rows {
                records.push(row?);
            }
            Ok(records)
        })
    }

    pub fn clear_listening_time(&self) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute_batch("DELETE FROM listening_daily; DELETE FROM listening_peer;")?;
            Ok(())
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::ListeningRecord;
    use crate::library_repository::LibraryDatabase;
    use crate::media_domain::{MediaCategory, MediaSourceProvider};

    fn record(day: &str, title: &str, listened_ms: u64) -> ListeningRecord {
        ListeningRecord {
            day: day.into(),
            media_id: "m1".into(),
            title: title.into(),
            author: "A".into(),
            source_provider: MediaSourceProvider::GoogleDrive,
            category: MediaCategory::Podcast,
            listened_ms,
        }
    }

    #[test]
    fn accumulates_per_day_filters_and_clears() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        db.add_listening_time(&record("2026-12-01", "Antes", 100))
            .expect("first");
        db.add_listening_time(&record("2026-12-01", "Depois", 50))
            .expect("same day");
        db.add_listening_time(&record("2026-12-05", "Depois", 7))
            .expect("other day");

        let all = db.list_listening_time(None).expect("all");
        assert_eq!(all.len(), 2);
        assert_eq!(all[0], record("2026-12-01", "Depois", 150));
        let recent = db.list_listening_time(Some("2026-12-02")).expect("recent");
        assert_eq!(recent.len(), 1);

        db.clear_listening_time().expect("clear");
        assert!(db.list_listening_time(None).expect("empty").is_empty());
    }

    #[test]
    fn rejects_a_malformed_day() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        for day in ["", "1/12/2026", "2026-12-1x"] {
            assert!(
                db.add_listening_time(&record(day, "T", 1)).is_err(),
                "{day}"
            );
        }
    }
}
