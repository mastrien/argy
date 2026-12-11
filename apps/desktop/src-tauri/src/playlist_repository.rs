use std::collections::HashMap;

use rusqlite::params;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::{map_media_row, LibraryDatabase};
use crate::media_domain::{MediaCategory, MediaItem, PlaylistCoverTile, PlaylistSummary};

const MOSAIC_TILE_LIMIT: usize = 4;

fn query_preview_covers(
    conn: &rusqlite::Connection,
) -> ArgyResult<HashMap<String, Vec<PlaylistCoverTile>>> {
    let mut stmt = conn.prepare(
        "SELECT pt.playlist_id, m.cover_art_path, m.category
         FROM playlist_tracks pt
         INNER JOIN media_items m ON m.id = pt.media_id
         ORDER BY pt.playlist_id, pt.position ASC",
    )?;
    let mut rows = stmt.query([])?;
    let mut covers: HashMap<String, Vec<PlaylistCoverTile>> = HashMap::new();
    while let Some(row) = rows.next()? {
        let tiles = covers.entry(row.get(0)?).or_default();
        if tiles.len() < MOSAIC_TILE_LIMIT {
            let category: String = row.get(2)?;
            tiles.push(PlaylistCoverTile {
                cover_art_path: row.get(1)?,
                category: MediaCategory::parse_db_value(&category)?,
            });
        }
    }
    Ok(covers)
}

impl LibraryDatabase {
    pub fn create_playlist(
        &self,
        playlist_id: &str,
        name: &str,
        created_at_epoch_ms: i64,
    ) -> ArgyResult<PlaylistSummary> {
        let trimmed_name = name.trim();
        if trimmed_name.is_empty() {
            return Err(ArgyError::InvalidInput(
                "O nome da playlist não pode estar vazio.".to_string(),
            ));
        }

        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO playlists (id, name, created_at_epoch_ms) VALUES (?1, ?2, ?3)",
                params![playlist_id, trimmed_name, created_at_epoch_ms],
            )?;
            Ok(PlaylistSummary {
                id: playlist_id.to_string(),
                name: trimmed_name.to_string(),
                track_count: 0,
                created_at_epoch_ms,
                preview_covers: Vec::new(),
            })
        })
    }

    pub fn list_playlists(&self) -> ArgyResult<Vec<PlaylistSummary>> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                "SELECT p.id, p.name, COUNT(pt.media_id) AS track_count, p.created_at_epoch_ms
                 FROM playlists p
                 LEFT JOIN playlist_tracks pt ON pt.playlist_id = p.id
                 GROUP BY p.id
                 ORDER BY p.created_at_epoch_ms DESC, p.name ASC",
            )?;
            let rows = stmt.query_map([], |row| {
                let count_raw: i64 = row.get(2)?;
                Ok(PlaylistSummary {
                    id: row.get(0)?,
                    name: row.get(1)?,
                    track_count: u64::try_from(count_raw.max(0)).unwrap_or(0),
                    created_at_epoch_ms: row.get(3)?,
                    preview_covers: Vec::new(),
                })
            })?;

            let mut covers = query_preview_covers(conn)?;
            let mut playlists = Vec::new();
            for row in rows {
                let mut playlist = row?;
                playlist.preview_covers = covers.remove(&playlist.id).unwrap_or_default();
                playlists.push(playlist);
            }
            Ok(playlists)
        })
    }

    pub fn delete_playlist(&self, playlist_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            let affected =
                conn.execute("DELETE FROM playlists WHERE id = ?1", params![playlist_id])?;
            if affected == 0 {
                return Err(ArgyError::NotFound(format!(
                    "Playlist '{playlist_id}' não encontrada."
                )));
            }
            Ok(())
        })
    }

    pub fn add_track_to_playlist(&self, playlist_id: &str, media_id: &str) -> ArgyResult<()> {
        self.add_tracks_to_playlist(playlist_id, &[media_id.to_string()])
    }

    /// Entram na ordem recebida, todas ou nenhuma; repetidas são ignoradas.
    pub fn add_tracks_to_playlist(
        &self,
        playlist_id: &str,
        media_ids: &[String],
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
            let playlist_exists: bool = transaction.query_row(
                "SELECT EXISTS(SELECT 1 FROM playlists WHERE id = ?1)",
                params![playlist_id],
                |row| row.get(0),
            )?;
            if !playlist_exists {
                return Err(ArgyError::NotFound(format!(
                    "Playlist '{playlist_id}' não encontrada."
                )));
            }
            for media_id in media_ids {
                let media_exists: bool = transaction.query_row(
                    "SELECT EXISTS(SELECT 1 FROM media_items WHERE id = ?1)",
                    params![media_id],
                    |row| row.get(0),
                )?;
                if !media_exists {
                    return Err(ArgyError::NotFound(format!(
                        "Áudio '{media_id}' não encontrado."
                    )));
                }
                transaction.execute(
                    "INSERT OR IGNORE INTO playlist_tracks (playlist_id, media_id, position)
                     SELECT ?1, ?2, COALESCE(MAX(position) + 1, 0)
                     FROM playlist_tracks WHERE playlist_id = ?1",
                    params![playlist_id, media_id],
                )?;
            }
            transaction.commit()?;
            Ok(())
        })
    }

    pub fn remove_track_from_playlist(&self, playlist_id: &str, media_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "DELETE FROM playlist_tracks WHERE playlist_id = ?1 AND media_id = ?2",
                params![playlist_id, media_id],
            )?;
            Ok(())
        })
    }

    pub fn list_playlist_tracks(&self, playlist_id: &str) -> ArgyResult<Vec<MediaItem>> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                "SELECT m.id, m.title, m.author, m.source_url, m.source_provider, m.duration_seconds,
                        m.category, m.is_category_manual, m.audio_format, m.bitrate_kbps,
                        m.file_path, m.cover_art_path, m.last_position_seconds, m.created_at_epoch_ms,
                        m.playback_start_seconds, m.playback_end_seconds
                 FROM playlist_tracks pt
                 INNER JOIN media_items m ON m.id = pt.media_id
                 WHERE pt.playlist_id = ?1
                 ORDER BY pt.position ASC",
            )?;
            let rows = stmt.query_map(params![playlist_id], map_media_row)?;
            let mut items = Vec::new();
            for row in rows {
                items.push(row?);
            }
            Ok(items)
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use crate::error::ArgyError;
    use crate::library_repository::LibraryDatabase;
    use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};

    fn insert_sample_track(db: &LibraryDatabase, id: &str, title: &str) {
        db.insert_media_item(NewMediaItemRecord {
            id: id.to_string(),
            title: title.to_string(),
            author: "Artista".to_string(),
            source_url: format!("https://youtu.be/{id}"),
            source_provider: MediaSourceProvider::Youtube,
            duration_seconds: 200,
            manual_category: None,
            audio_format: AudioOutputFormat::Mp3,
            bitrate_kbps: 320,
            file_path: format!("C:/Argy/{id}.mp3"),
            cover_art_path: None,
            created_at_epoch_ms: 1_700_000_000_000,
        })
        .expect("insert sample track");
    }

    #[test]
    fn manages_playlist_tracks_in_order_and_cascades_deletes() {
        let db = LibraryDatabase::open_in_memory(Path::new("C:/Argy")).expect("open in-memory db");
        assert!(matches!(
            db.create_playlist("pl-0", "   ", 100),
            Err(ArgyError::InvalidInput(_))
        ));

        let created = db
            .create_playlist("pl-1", "Foco Noturno", 100)
            .expect("create playlist");
        assert_eq!(created.track_count, 0);

        insert_sample_track(&db, "t1", "Faixa Um");
        insert_sample_track(&db, "t2", "Faixa Dois");

        db.add_track_to_playlist("pl-1", "t1").expect("add t1");
        db.add_track_to_playlist("pl-1", "t2").expect("add t2");
        db.add_track_to_playlist("pl-1", "t1")
            .expect("duplicate add is idempotent");

        let tracks = db.list_playlist_tracks("pl-1").expect("list tracks");
        assert_eq!(
            tracks.iter().map(|t| t.id.as_str()).collect::<Vec<_>>(),
            vec!["t1", "t2"]
        );

        db.delete_media_item("t1").expect("delete t1");
        let after_cascade = db.list_playlist_tracks("pl-1").expect("list after cascade");
        assert_eq!(after_cascade.len(), 1);
        assert_eq!(after_cascade[0].id, "t2");

        let summaries = db.list_playlists().expect("list summaries");
        assert_eq!(summaries[0].track_count, 1);
    }

    #[test]
    fn adds_a_batch_in_order_or_nothing_at_all() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        db.create_playlist("pl-1", "Lote", 1).expect("playlist");
        for id in ["a", "b", "c"] {
            db.insert_media_item(crate::media_domain::NewMediaItemRecord {
                id: id.into(),
                title: id.into(),
                author: "x".into(),
                source_url: "https://youtu.be/x".into(),
                source_provider: crate::media_domain::MediaSourceProvider::Youtube,
                duration_seconds: 10,
                manual_category: None,
                audio_format: crate::media_domain::AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: format!("{id}.mp3"),
                cover_art_path: None,
                created_at_epoch_ms: 1,
            })
            .expect("media");
        }
        let ids = |list: &[&str]| list.iter().map(|id| id.to_string()).collect::<Vec<_>>();
        let tracks = || {
            db.list_playlist_tracks("pl-1")
                .expect("tracks")
                .into_iter()
                .map(|item| item.id)
                .collect::<Vec<_>>()
        };

        db.add_tracks_to_playlist("pl-1", &ids(&["c", "a"]))
            .expect("batch");
        assert!(db
            .add_tracks_to_playlist("pl-1", &ids(&["b", "missing"]))
            .is_err());
        assert_eq!(tracks(), ids(&["c", "a"]));

        db.add_tracks_to_playlist("pl-1", &ids(&["a", "b", "b"]))
            .expect("repeated");
        assert_eq!(tracks(), ids(&["c", "a", "b"]));
    }

    #[test]
    fn summarizes_the_first_four_covers_in_playlist_order() {
        let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
        db.create_playlist("pl-1", "Capas", 1).expect("playlist");
        db.create_playlist("pl-2", "Vazia", 2).expect("playlist");
        let ids: Vec<String> = ["e", "d", "c", "b", "a"].map(String::from).to_vec();
        for id in &ids {
            db.insert_media_item(crate::media_domain::NewMediaItemRecord {
                id: id.clone(),
                title: id.clone(),
                author: "x".into(),
                source_url: "https://youtu.be/x".into(),
                source_provider: crate::media_domain::MediaSourceProvider::Youtube,
                duration_seconds: 10,
                manual_category: None,
                audio_format: crate::media_domain::AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: format!("{id}.mp3"),
                cover_art_path: (id != "d").then(|| format!("{id}.jpg")),
                created_at_epoch_ms: 1,
            })
            .expect("media");
        }
        db.add_tracks_to_playlist("pl-1", &ids).expect("tracks");

        let playlists = db.list_playlists().expect("list");
        let covers = |id: &str| {
            let playlist = playlists.iter().find(|p| p.id == id).expect("playlist");
            playlist
                .preview_covers
                .iter()
                .map(|tile| tile.cover_art_path.clone())
                .collect::<Vec<_>>()
        };

        let some = |name: &str| Some(name.to_string());
        assert_eq!(
            covers("pl-1"),
            vec![some("e.jpg"), None, some("c.jpg"), some("b.jpg")]
        );
        assert!(covers("pl-2").is_empty());
    }
}
