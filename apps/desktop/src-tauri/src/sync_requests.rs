//! Pedidos de "baixar do par" feitos no PC (docs/spec-sync.md, seção 5). Só o
//! PC escuta conexões: o celular lê os pedidos e envia quando está aberto. A
//! tabela também é o histórico desses downloads.

use std::collections::HashSet;

use rusqlite::{params, Connection, OptionalExtension};
use serde::{Deserialize, Serialize};

use crate::download_source_stage::now_epoch_ms;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sync_protocol::is_valid_id;

const MAX_REPORTED_IDS: usize = 20_000;

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PhoneReport {
    /// Faixas que o celular conhece mas não tem o áudio.
    pub missing_audio: Vec<String>,
}

#[derive(Debug, Clone, Serialize)]
pub struct WantedByComputer {
    pub requested: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct PeerTrack {
    pub id: String,
    pub title: String,
    pub author: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PeerRequest {
    pub id: String,
    pub title: String,
    /// `pending`, `receiving`, `done` ou `failed`.
    pub status: String,
    pub percent: u8,
    pub message: Option<String>,
    pub requested_at_epoch_ms: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PeerOverview {
    pub only_on_phone: Vec<PeerTrack>,
    pub only_on_computer: Vec<PeerTrack>,
    pub requests: Vec<PeerRequest>,
}

pub fn ensure_request_schema(conn: &Connection) -> ArgyResult<()> {
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS sync_requests (
            media_id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            status TEXT NOT NULL,
            percent INTEGER NOT NULL DEFAULT 0,
            message TEXT,
            requested_at_epoch_ms INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS sync_phone_missing (media_id TEXT PRIMARY KEY);",
    )?;
    Ok(())
}

/// Um pedido perde o sentido quando a entrada ganhou áudio por outro caminho
/// ou saiu da biblioteca.
fn drop_settled_requests(conn: &Connection) -> ArgyResult<()> {
    conn.execute(
        "DELETE FROM sync_requests WHERE status = 'pending'
         AND media_id NOT IN (SELECT id FROM media_items WHERE file_path = '')",
        [],
    )?;
    Ok(())
}

fn tracks(conn: &Connection, filter: &str) -> ArgyResult<Vec<PeerTrack>> {
    let mut stmt = conn.prepare(&format!(
        "SELECT id, title, author FROM media_items WHERE {filter}
         ORDER BY title COLLATE NOCASE, id"
    ))?;
    let rows = stmt.query_map([], |row| {
        Ok(PeerTrack {
            id: row.get(0)?,
            title: row.get(1)?,
            author: row.get(2)?,
        })
    })?;
    Ok(rows.collect::<Result<_, _>>()?)
}

fn requests(conn: &Connection) -> ArgyResult<Vec<PeerRequest>> {
    let mut stmt = conn.prepare(
        "SELECT media_id, title, status, percent, message, requested_at_epoch_ms
         FROM sync_requests ORDER BY requested_at_epoch_ms DESC, media_id",
    )?;
    let rows = stmt.query_map([], |row| {
        Ok(PeerRequest {
            id: row.get(0)?,
            title: row.get(1)?,
            status: row.get(2)?,
            percent: row.get(3)?,
            message: row.get(4)?,
            requested_at_epoch_ms: row.get(5)?,
        })
    })?;
    Ok(rows.collect::<Result<_, _>>()?)
}

impl LibraryDatabase {
    pub fn peer_overview(&self) -> ArgyResult<PeerOverview> {
        self.with_connection(|conn| {
            drop_settled_requests(conn)?;
            let requests = requests(conn)?;
            let open: HashSet<&str> = requests
                .iter()
                .filter(|request| request.status == "pending" || request.status == "receiving")
                .map(|request| request.id.as_str())
                .collect();
            let mut only_on_phone = tracks(
                conn,
                "file_path = '' AND id NOT IN (SELECT media_id FROM sync_phone_missing)",
            )?;
            only_on_phone.retain(|track| !open.contains(track.id.as_str()));
            let only_on_computer = tracks(
                conn,
                "file_path != '' AND id IN (SELECT media_id FROM sync_phone_missing)",
            )?;
            Ok(PeerOverview {
                only_on_phone,
                only_on_computer,
                requests,
            })
        })
    }

    /// Só se pede o que aqui é uma entrada sem áudio.
    pub fn request_peer_track(&self, media_id: &str) -> ArgyResult<()> {
        let created = self.with_connection(|conn| {
            Ok(conn.execute(
                "INSERT OR REPLACE INTO sync_requests
                     (media_id, title, status, percent, message, requested_at_epoch_ms)
                 SELECT id, title, 'pending', 0, NULL, ?2 FROM media_items
                 WHERE id = ?1 AND file_path = ''
                   AND NOT EXISTS (SELECT 1 FROM sync_requests
                                   WHERE media_id = ?1 AND status = 'receiving')",
                params![media_id, now_epoch_ms()],
            )?)
        })?;
        if created == 0 {
            return Err(ArgyError::InvalidInput(
                "Esta faixa não pode ser pedida agora.".to_string(),
            ));
        }
        Ok(())
    }

    /// Cancela um pedido ou tira um resultado do histórico. Um envio que já está
    /// chegando não se cancela: ele preencheria a entrada sem deixar registro.
    pub fn forget_peer_request(&self, media_id: &str) -> ArgyResult<()> {
        let is_receiving = self.with_connection(|conn| {
            conn.execute(
                "DELETE FROM sync_requests WHERE media_id = ?1 AND status != 'receiving'",
                params![media_id],
            )?;
            let left: Option<i64> = conn
                .query_row(
                    "SELECT 1 FROM sync_requests WHERE media_id = ?1",
                    params![media_id],
                    |row| row.get(0),
                )
                .optional()?;
            Ok(left.is_some())
        })?;
        if is_receiving {
            return Err(ArgyError::InvalidInput(
                "Esta faixa já está chegando do celular.".to_string(),
            ));
        }
        Ok(())
    }

    /// Guarda o que falta no celular e devolve o que o PC quer dele.
    pub fn exchange_requests(&self, report: &PhoneReport) -> ArgyResult<WantedByComputer> {
        let is_valid = report.missing_audio.len() <= MAX_REPORTED_IDS
            && report.missing_audio.iter().all(|id| is_valid_id(id));
        if !is_valid {
            return Err(ArgyError::InvalidInput(
                "O relatório do celular veio inválido.".to_string(),
            ));
        }
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
            transaction.execute("DELETE FROM sync_phone_missing", [])?;
            for id in &report.missing_audio {
                transaction.execute(
                    "INSERT OR IGNORE INTO sync_phone_missing (media_id) VALUES (?1)",
                    params![id],
                )?;
            }
            drop_settled_requests(&transaction)?;
            // O celular conhece a faixa e não tem o áudio: esperar não adianta.
            transaction.execute(
                "UPDATE sync_requests SET status = 'failed',
                     message = 'O celular também não tem este áudio.'
                 WHERE status = 'pending'
                   AND media_id IN (SELECT media_id FROM sync_phone_missing)",
                [],
            )?;
            let requested = transaction
                .prepare(
                    "SELECT r.media_id FROM sync_requests r
                     JOIN media_items m ON m.id = r.media_id
                     WHERE r.status = 'pending' AND m.file_path = ''
                     ORDER BY r.requested_at_epoch_ms, r.media_id",
                )?
                .query_map([], |row| row.get(0))?
                .collect::<Result<Vec<String>, _>>()?;
            transaction.commit()?;
            Ok(WantedByComputer { requested })
        })
    }

    /// `true` se há um pedido à espera e a entrada segue sem áudio.
    pub fn is_peer_track_wanted(&self, media_id: &str) -> ArgyResult<bool> {
        self.with_connection(|conn| {
            let found: Option<i64> = conn
                .query_row(
                    "SELECT 1 FROM sync_requests r JOIN media_items m ON m.id = r.media_id
                     WHERE r.media_id = ?1 AND r.status = 'pending' AND m.file_path = ''",
                    params![media_id],
                    |row| row.get(0),
                )
                .optional()?;
            Ok(found.is_some())
        })
    }

    /// Passa o pedido a `receiving`; `false` se ele não esperava por isto.
    pub fn begin_peer_upload(&self, media_id: &str) -> ArgyResult<bool> {
        if !self.is_peer_track_wanted(media_id)? {
            return Ok(false);
        }
        self.with_connection(|conn| {
            let changed = conn.execute(
                "UPDATE sync_requests SET status = 'receiving', percent = 0, message = NULL
                 WHERE media_id = ?1 AND status = 'pending'",
                params![media_id],
            )?;
            Ok(changed > 0)
        })
    }

    pub fn record_peer_progress(&self, media_id: &str, percent: u8) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE sync_requests SET percent = ?2
                 WHERE media_id = ?1 AND status = 'receiving'",
                params![media_id, percent],
            )?;
            Ok(())
        })
    }

    /// Sem `failure`, o envio deu certo.
    pub fn finish_peer_upload(&self, media_id: &str, failure: Option<&str>) -> ArgyResult<()> {
        let status = if failure.is_some() { "failed" } else { "done" };
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE sync_requests SET status = ?2, message = ?3,
                     percent = CASE WHEN ?3 IS NULL THEN 100 ELSE percent END
                 WHERE media_id = ?1",
                params![media_id, status, failure],
            )?;
            Ok(())
        })
    }

    /// Um envio cortado pelo fim do servidor não fica "recebendo" para sempre.
    pub fn recover_peer_uploads(&self) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE sync_requests SET status = 'failed',
                     message = 'O envio foi interrompido. Peça de novo.'
                 WHERE status = 'receiving'",
                [],
            )?;
            Ok(())
        })
    }
}
