//! Músicas repetidas, reconhecidas pelo hash do stream de áudio: tags e capa
//! diferentes não mudam o resultado.

use std::path::Path;

use rusqlite::{params, OptionalExtension};
use serde::Serialize;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaItem};

/// Diferença de duração ainda aceita entre duas cópias do mesmo áudio.
const DURATION_TOLERANCE_SECONDS: u64 = 2;

pub type HashFile<'a> = dyn Fn(&Path) -> ArgyResult<String> + 'a;

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct HashedAudio {
    pub audio_hash: String,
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

    /// A cópia mantida herda o lugar da removida nas playlists, e a removida
    /// sai da biblioteca, tudo ou nada.
    fn replace_media_item(&self, removed_id: &str, kept_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            let transaction = conn.unchecked_transaction()?;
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

/// Hash e tamanho de uma faixa, calculando e gravando o que faltar. `None`
/// quando o arquivo não existe ou não pode ser lido.
pub fn resolve_media_hash(
    db: &LibraryDatabase,
    media_id: &str,
    hash_file: &HashFile<'_>,
) -> ArgyResult<Option<HashedAudio>> {
    let item = db.get_media_item(media_id)?;
    let size_bytes = file_size(&item.file_path);
    if size_bytes == 0 {
        return Ok(None);
    }
    if let Some(audio_hash) = db.get_audio_hash(media_id)? {
        return Ok(Some(HashedAudio {
            audio_hash,
            size_bytes,
        }));
    }
    let Ok(audio_hash) = hash_file(Path::new(&item.file_path)) else {
        return Ok(None);
    };
    db.set_audio_hash(media_id, &audio_hash)?;
    Ok(Some(HashedAudio {
        audio_hash,
        size_bytes,
    }))
}

/// Faixa já salva com o mesmo áudio. As antigas sem hash só são lidas quando
/// formato e duração batem.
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
        let resolved = resolve_media_hash(db, &item.id, hash_file)?;
        if resolved.is_some_and(|found| found.audio_hash == audio_hash) {
            return Ok(Some(item));
        }
    }
    Ok(None)
}

/// Remove uma cópia e devolve os bytes liberados. Só age quando as duas têm o
/// mesmo hash e o arquivo que fica está no disco.
pub fn remove_duplicate_media(
    db: &LibraryDatabase,
    kept_id: &str,
    duplicate_id: &str,
) -> ArgyResult<u64> {
    let kept = db.get_media_item(kept_id)?;
    let duplicate = db.get_media_item(duplicate_id)?;
    let kept_hash = db.get_audio_hash(kept_id)?;
    if kept_id == duplicate_id
        || kept_hash.is_none()
        || kept_hash != db.get_audio_hash(duplicate_id)?
    {
        return Err(ArgyError::InvalidInput(
            "As faixas não têm o mesmo áudio.".to_string(),
        ));
    }
    if file_size(&kept.file_path) == 0 {
        return Err(ArgyError::NotFound(format!(
            "O arquivo de \"{}\", que seria mantido, não está no disco.",
            kept.title
        )));
    }
    db.replace_media_item(duplicate_id, kept_id)?;
    if let Some(cover) = &duplicate.cover_art_path {
        if kept.cover_art_path.as_ref() != Some(cover) {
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
