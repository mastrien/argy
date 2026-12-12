//! O que a sincronização lê e grava no SQLite.

use std::collections::HashMap;
use std::path::Path;

use rusqlite::{params, Connection, OptionalExtension};
use uuid::Uuid;

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{MediaItem, MediaLibraryFilter};
use crate::sync_protocol::{
    validate_sync_changes, SyncApplyReport, SyncChanges, SyncPlaylist, SyncSnapshot, SyncTrack,
    SyncTrackChange, SYNC_PROTOCOL_VERSION,
};

pub const DEFAULT_SYNC_PORT: u16 = 7420;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SyncServerConfig {
    /// Identifica este PC para o celular; sobrevive à troca do token.
    pub server_id: String,
    pub token: String,
    pub is_enabled: bool,
    pub port: u16,
}

fn new_token() -> String {
    // Dois UUID v4: 244 bits do gerador do sistema.
    format!("{}{}", Uuid::new_v4().simple(), Uuid::new_v4().simple())
}

pub fn ensure_sync_schema(conn: &Connection) -> ArgyResult<()> {
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS sync_server (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            server_id TEXT NOT NULL,
            token TEXT NOT NULL,
            enabled INTEGER NOT NULL DEFAULT 0,
            port INTEGER NOT NULL
        );",
    )?;
    conn.execute(
        "INSERT OR IGNORE INTO sync_server (id, server_id, token, enabled, port)
         VALUES (1, ?1, ?2, 0, ?3)",
        params![Uuid::new_v4().to_string(), new_token(), DEFAULT_SYNC_PORT],
    )?;
    Ok(())
}

fn last_played_times(conn: &Connection) -> ArgyResult<HashMap<String, i64>> {
    let mut stmt = conn.prepare(
        "SELECT media_id, MAX(occurred_at_epoch_ms) FROM playback_events GROUP BY media_id",
    )?;
    let rows = stmt.query_map([], |row| Ok((row.get(0)?, row.get(1)?)))?;
    Ok(rows.collect::<Result<_, _>>()?)
}

fn playlists_with_tracks(conn: &Connection) -> ArgyResult<Vec<SyncPlaylist>> {
    let mut stmt =
        conn.prepare("SELECT id, name, created_at_epoch_ms FROM playlists ORDER BY id")?;
    let mut tracks = conn
        .prepare("SELECT media_id FROM playlist_tracks WHERE playlist_id = ?1 ORDER BY position")?;
    let mut playlists = stmt
        .query_map([], |row| {
            Ok(SyncPlaylist {
                id: row.get(0)?,
                name: row.get(1)?,
                created_at_epoch_ms: row.get(2)?,
                track_ids: Vec::new(),
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;
    for playlist in &mut playlists {
        playlist.track_ids = tracks
            .query_map(params![playlist.id], |row| row.get(0))?
            .collect::<Result<_, _>>()?;
    }
    Ok(playlists)
}

fn is_file(path: &str) -> bool {
    !path.is_empty() && Path::new(path).is_file()
}

fn sync_track(item: MediaItem, audio_hash: Option<String>, played_at: Option<i64>) -> SyncTrack {
    SyncTrack {
        has_audio: is_file(&item.file_path),
        has_cover: item.cover_art_path.as_deref().is_some_and(is_file),
        id: item.id,
        title: item.title,
        author: item.author,
        source_url: item.source_url,
        source_provider: item.source_provider,
        duration_seconds: item.duration_seconds,
        category: item.category,
        is_category_manual: item.is_category_manual,
        audio_format: item.audio_format,
        bitrate_kbps: item.bitrate_kbps,
        audio_hash,
        playback_start_seconds: item.playback_start_seconds,
        playback_end_seconds: item.playback_end_seconds,
        last_position_seconds: item.last_position_seconds,
        last_played_at_epoch_ms: played_at,
        created_at_epoch_ms: item.created_at_epoch_ms,
    }
}

fn update_track(conn: &Connection, change: &SyncTrackChange) -> ArgyResult<bool> {
    let changed = conn.execute(
        "UPDATE media_items SET title = ?2, author = ?3, category = ?4,
             is_category_manual = ?5, playback_start_seconds = ?6,
             playback_end_seconds = ?7, last_position_seconds = ?8
         WHERE id = ?1",
        params![
            change.id,
            change.title.trim(),
            change.author.trim(),
            change.category.as_str(),
            change.is_category_manual,
            change.playback_start_seconds,
            change.playback_end_seconds,
            change.last_position_seconds,
        ],
    )?;
    Ok(changed > 0)
}

fn save_playlist(conn: &Connection, playlist: &SyncPlaylist) -> ArgyResult<()> {
    conn.execute(
        "INSERT INTO playlists (id, name, created_at_epoch_ms) VALUES (?1, ?2, ?3)
         ON CONFLICT(id) DO UPDATE SET name = excluded.name",
        params![
            playlist.id,
            playlist.name.trim(),
            playlist.created_at_epoch_ms
        ],
    )?;
    conn.execute(
        "DELETE FROM playlist_tracks WHERE playlist_id = ?1",
        params![playlist.id],
    )?;
    let mut position = 0;
    for media_id in &playlist.track_ids {
        let added = conn.execute(
            "INSERT INTO playlist_tracks (playlist_id, media_id, position)
             SELECT ?1, id, ?3 FROM media_items WHERE id = ?2",
            params![playlist.id, media_id, position],
        )?;
        position += added;
    }
    Ok(())
}

impl LibraryDatabase {
    pub fn get_sync_config(&self) -> ArgyResult<SyncServerConfig> {
        self.with_connection(|conn| {
            let config = conn.query_row(
                "SELECT server_id, token, enabled, port FROM sync_server WHERE id = 1",
                [],
                |row| {
                    Ok(SyncServerConfig {
                        server_id: row.get(0)?,
                        token: row.get(1)?,
                        is_enabled: row.get(2)?,
                        port: row.get(3)?,
                    })
                },
            )?;
            Ok(config)
        })
    }

    pub fn set_sync_enabled(&self, is_enabled: bool) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute("UPDATE sync_server SET enabled = ?1", params![is_enabled])?;
            Ok(())
        })
    }

    /// Troca o token: o celular pareado precisa ler o QR de novo.
    pub fn reset_sync_token(&self) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute("UPDATE sync_server SET token = ?1", params![new_token()])?;
            Ok(())
        })
    }

    pub fn build_sync_snapshot(&self) -> ArgyResult<SyncSnapshot> {
        let items = self.list_media_items(MediaLibraryFilter::default())?;
        let mut tracks = Vec::with_capacity(items.len());
        let played = self.with_connection(last_played_times)?;
        for item in items {
            // Excluída entre a listagem e aqui: fica fora deste retrato.
            let hash = self.with_connection(|conn| {
                Ok(conn
                    .query_row(
                        "SELECT audio_hash FROM media_items WHERE id = ?1",
                        params![item.id],
                        |row| row.get::<_, Option<String>>(0),
                    )
                    .optional()?)
            })?;
            if let Some(hash) = hash {
                let played_at = played.get(&item.id).copied();
                tracks.push(sync_track(item, hash, played_at));
            }
        }
        Ok(SyncSnapshot {
            protocol_version: SYNC_PROTOCOL_VERSION,
            tracks,
            playlists: self.with_connection(playlists_with_tracks)?,
        })
    }

    /// Tudo ou nada: um lote inválido ou uma falha não deixa metade aplicada.
    pub fn apply_sync_changes(&self, changes: &SyncChanges) -> ArgyResult<SyncApplyReport> {
        validate_sync_changes(changes)?;
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
            let mut report = SyncApplyReport::default();
            for change in &changes.tracks {
                if update_track(&transaction, change)? {
                    report.updated_tracks += 1;
                } else {
                    report.unknown_track_ids.push(change.id.clone());
                }
            }
            for playlist_id in &changes.removed_playlist_ids {
                report.removed_playlists += transaction
                    .execute("DELETE FROM playlists WHERE id = ?1", params![playlist_id])?;
            }
            for playlist in &changes.playlists {
                save_playlist(&transaction, playlist)?;
                report.saved_playlists += 1;
            }
            transaction.commit()?;
            Ok(report)
        })
    }
}
