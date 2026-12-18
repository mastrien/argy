//! Músicas repetidas: deduplicação da biblioteca e de downloads por link
//! canônico de origem; o hash do áudio continua mantido para Sync e pacotes.

use std::path::Path;

use rusqlite::{params, OptionalExtension};
use serde::Serialize;

use crate::download_domain::canonical_media_source_key;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaItem, MediaSourceProvider};

/// Diferença de duração ainda aceita entre duas cópias do mesmo áudio.
const DURATION_TOLERANCE_SECONDS: u64 = 2;

pub type HashFile<'a> = dyn Fn(&Path) -> ArgyResult<String> + 'a;

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MediaSourceDuplicateInfo {
    pub source_key: String,
    pub size_bytes: u64,
}

fn file_size(path: &str) -> u64 {
    std::fs::metadata(path).map_or(0, |meta| meta.len())
}

impl LibraryDatabase {
    pub fn get_audio_hash(&self, media_id: &str) -> ArgyResult<Option<String>> {
        self.with_connection(|conn| {
            let hash = conn
                .query_row(
                    "SELECT audio_hash FROM media_items WHERE id = ?1",
                    params![media_id],
                    |row| row.get::<_, Option<String>>(0),
                )
                .optional()?;
            Ok(hash.flatten())
        })
    }

    pub fn set_audio_hash(&self, media_id: &str, audio_hash: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET audio_hash = ?1 WHERE id = ?2",
                params![audio_hash, media_id],
            )?;
            Ok(())
        })
    }

    /// A cópia mantida herda o lugar da removida nas playlists (e a capa, se
    /// não tiver uma), e a removida sai da biblioteca, tudo ou nada.
    fn replace_media_item(&self, removed_id: &str, kept_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
            // Os arquivos foram lidos antes: a mantida ainda precisa existir.
            let kept_exists: bool = transaction.query_row(
                "SELECT EXISTS(SELECT 1 FROM media_items WHERE id = ?1)",
                params![kept_id],
                |row| row.get(0),
            )?;
            if !kept_exists {
                return Err(ArgyError::NotFound(
                    "A faixa que seria mantida não existe mais.".to_string(),
                ));
            }
            transaction.execute(
                "UPDATE media_items SET cover_art_path =
                     (SELECT cover_art_path FROM media_items WHERE id = ?2)
                 WHERE id = ?1 AND cover_art_path IS NULL",
                params![kept_id, removed_id],
            )?;
            transaction.execute(
                "UPDATE OR IGNORE playlist_tracks SET media_id = ?1 WHERE media_id = ?2",
                params![kept_id, removed_id],
            )?;
            // Sobra só onde a mantida já estava: a repetida sai da playlist.
            transaction.execute(
                "DELETE FROM playlist_tracks WHERE media_id = ?1",
                params![removed_id],
            )?;
            transaction.execute("DELETE FROM media_items WHERE id = ?1", params![removed_id])?;
            transaction.commit()?;
            Ok(())
        })
    }
}

/// Lê o arquivo de novo e atualiza o hash gravado: o arquivo pode ter sido
/// alterado fora do app. `None` quando não dá para ler.
fn reread_media_hash(
    db: &LibraryDatabase,
    item: &MediaItem,
    hash_file: &HashFile<'_>,
) -> ArgyResult<Option<String>> {
    if file_size(&item.file_path) == 0 {
        return Ok(None);
    }
    let Ok(audio_hash) = hash_file(Path::new(&item.file_path)) else {
        return Ok(None);
    };
    db.set_audio_hash(&item.id, &audio_hash)?;
    Ok(Some(audio_hash))
}

/// Chave canônica do link e tamanho em disco da faixa, sem decodificar áudio.
/// `None` quando o arquivo não existe ou o link não identifica a origem.
pub fn resolve_media_source_info(
    db: &LibraryDatabase,
    media_id: &str,
) -> ArgyResult<Option<MediaSourceDuplicateInfo>> {
    let item = db.get_media_item(media_id)?;
    let size_bytes = file_size(&item.file_path);
    if size_bytes == 0 {
        return Ok(None);
    }
    let Some(source_key) = canonical_media_source_key(item.source_provider, &item.source_url)
    else {
        return Ok(None);
    };
    Ok(Some(MediaSourceDuplicateInfo {
        source_key,
        size_bytes,
    }))
}

/// Faixa já salva com áudio local proveniente do mesmo link canônico.
/// Entradas sem áudio (Sync) são ignoradas para que possam ser preenchidas.
pub fn find_duplicate_media_by_link(
    db: &LibraryDatabase,
    provider: MediaSourceProvider,
    source_url: &str,
) -> ArgyResult<Option<MediaItem>> {
    let Some(wanted_key) = canonical_media_source_key(provider, source_url) else {
        return Ok(None);
    };
    for item in db.list_media_items(Default::default())? {
        if item.file_path.is_empty() {
            continue;
        }
        if canonical_media_source_key(item.source_provider, &item.source_url).as_deref()
            != Some(wanted_key.as_str())
        {
            continue;
        }
        if file_size(&item.file_path) > 0 {
            return Ok(Some(item));
        }
    }
    Ok(None)
}

/// Faixa já salva com o mesmo áudio (usado na importação de pacotes `.zip`).
/// As antigas sem hash só são lidas quando formato e duração batem.
pub fn find_duplicate_media(
    db: &LibraryDatabase,
    audio_hash: &str,
    format: AudioOutputFormat,
    duration_seconds: u64,
    hash_file: &HashFile<'_>,
) -> ArgyResult<Option<MediaItem>> {
    for item in db.list_media_items(Default::default())? {
        let stored = db.get_audio_hash(&item.id)?;
        let is_candidate = stored.is_none()
            && item.audio_format == format
            && (duration_seconds == 0
                || item.duration_seconds == 0
                || item.duration_seconds.abs_diff(duration_seconds) <= DURATION_TOLERANCE_SECONDS);
        if stored.as_deref() != Some(audio_hash) && !is_candidate {
            continue;
        }
        // Antes de descartar um download novo, a antiga é lida de verdade.
        if reread_media_hash(db, &item, hash_file)?.as_deref() == Some(audio_hash) {
            return Ok(Some(item));
        }
    }
    Ok(None)
}

/// Remove uma cópia com o mesmo link canônico e devolve os bytes liberados.
/// Só apaga quando a faixa mantida continua presente no disco.
pub fn remove_duplicate_media_by_link(
    db: &LibraryDatabase,
    kept_id: &str,
    duplicate_id: &str,
) -> ArgyResult<u64> {
    let kept = db.get_media_item(kept_id)?;
    let duplicate = db.get_media_item(duplicate_id)?;
    if kept_id == duplicate_id {
        return Err(ArgyError::InvalidInput(
            "Uma faixa não é cópia de si mesma.".to_string(),
        ));
    }
    if kept.file_path.is_empty() || file_size(&kept.file_path) == 0 {
        return Err(ArgyError::NotFound(format!(
            "Não foi possível ler o arquivo de \"{}\", que seria mantido.",
            kept.title
        )));
    }
    let kept_key = canonical_media_source_key(kept.source_provider, &kept.source_url);
    let duplicate_key =
        canonical_media_source_key(duplicate.source_provider, &duplicate.source_url);
    if kept_key.is_none() || kept_key != duplicate_key {
        return Err(ArgyError::InvalidInput(
            "As faixas não vêm mais do mesmo link de origem. Verifique de novo.".to_string(),
        ));
    }
    db.replace_media_item(duplicate_id, kept_id)?;
    if let Some(cover) = &duplicate.cover_art_path {
        if db.get_media_item(kept_id)?.cover_art_path.as_ref() != Some(cover) {
            let _ = std::fs::remove_file(cover);
        }
    }
    if duplicate.file_path == kept.file_path {
        return Ok(0);
    }
    let freed = file_size(&duplicate.file_path);
    match std::fs::remove_file(&duplicate.file_path) {
        Err(err) if err.kind() != std::io::ErrorKind::NotFound => Err(ArgyError::Io(format!(
            "\"{}\" saiu da biblioteca, mas o arquivo não pôde ser apagado: {err}",
            duplicate.title
        ))),
        _ => Ok(freed),
    }
}
