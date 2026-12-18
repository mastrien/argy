//! Entradas sem áudio (faixas que só o celular tem). Quando o computador obtém
//! a música, o arquivo vai para a entrada: `id`, playlists e ajustes ficam.

use rusqlite::params;

use crate::download_domain::has_same_canonical_source;
use crate::download_source_stage::now_epoch_ms;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    AudioOutputFormat, MediaCategory, MediaItem, MediaLibraryFilter, MediaSourceProvider,
    NewMediaItemRecord,
};
use crate::package_import::discard_imported_tracks;

/// Diferença de duração ainda aceita entre duas cópias da mesma origem.
const DURATION_TOLERANCE_SECONDS: u64 = 2;

pub struct WantedAudio<'a> {
    /// Vazio antes de o arquivo existir.
    pub audio_hash: Option<&'a str>,
    pub source_provider: MediaSourceProvider,
    pub source_url: &'a str,
    pub duration_seconds: u64,
}

pub struct FilledAudio {
    pub file_path: String,
    pub cover_art_path: Option<String>,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
    pub duration_seconds: u64,
    pub audio_hash: String,
    /// Escolhida agora pelo usuário; sem ela fica a da entrada.
    pub category: Option<MediaCategory>,
}

fn only<T>(mut found: Vec<T>) -> Option<T> {
    if found.len() == 1 {
        found.pop()
    } else {
        None
    }
}

/// A entrada que esta música preencheria: pelo hash, senão pela origem e
/// duração. Na dúvida, nenhuma.
pub fn find_empty_entry(
    db: &LibraryDatabase,
    wanted: &WantedAudio<'_>,
) -> ArgyResult<Option<MediaItem>> {
    let entries: Vec<MediaItem> = db
        .list_media_items(MediaLibraryFilter::default())?
        .into_iter()
        .filter(|item| item.file_path.is_empty())
        .collect();
    if let Some(hash) = wanted.audio_hash {
        let mut same_hash = Vec::new();
        for item in &entries {
            if db.get_audio_hash(&item.id)?.as_deref() == Some(hash) {
                same_hash.push(item.clone());
            }
        }
        if let Some(entry) = only(same_hash) {
            return Ok(Some(entry));
        }
    }
    let same_source = entries.into_iter().filter(|item| {
        !wanted.source_url.is_empty()
            && has_same_canonical_source(
                item.source_provider,
                &item.source_url,
                wanted.source_provider,
                wanted.source_url,
            )
            && item.duration_seconds.abs_diff(wanted.duration_seconds) <= DURATION_TOLERANCE_SECONDS
    });
    Ok(only(same_source.collect()))
}

/// Guarda o áudio baixado: preenche a entrada que o esperava ou cria a faixa.
/// Devolve o `id` onde ficou.
pub fn save_downloaded_audio(
    db: &LibraryDatabase,
    job_id: &str,
    record: NewMediaItemRecord,
    audio_hash: &str,
) -> ArgyResult<String> {
    let wanted = WantedAudio {
        audio_hash: Some(audio_hash),
        source_provider: record.source_provider,
        source_url: &record.source_url,
        duration_seconds: record.duration_seconds,
    };
    if let Some(entry) = find_empty_entry(db, &wanted)? {
        let audio = FilledAudio::from_record(&record, audio_hash);
        if db.fill_empty_entry(&entry.id, &audio)? {
            // Só depois de preencher: até lá, refazer o download é o certo. A
            // entrada já aponta para o arquivo, então uma falha aqui não pode
            // subir: quem chama apagaria o áudio.
            if let Err(err) = db.link_download_result_media(job_id, &entry.id, now_epoch_ms()) {
                eprintln!("Download não vinculado à faixa: {err}");
            }
            return Ok(entry.id);
        }
    }
    let media_id = record.id.clone();
    // Vinculado antes de indexar: se o app fechar no meio, o job é concluído
    // na abertura em vez de gerar outra mídia numa nova tentativa.
    db.link_download_result_media(job_id, &media_id, now_epoch_ms())?;
    db.insert_media_item(record)?;
    // Sem o hash a faixa continua válida; a deduplicação o calcula depois.
    if let Err(err) = db.set_audio_hash(&media_id, audio_hash) {
        eprintln!("Hash do áudio não gravado: {err}");
    }
    Ok(media_id)
}

/// Entradas sem áudio que uma importação preencheu nesta sessão.
pub type FilledIds = std::collections::HashSet<String>;

/// Anota quando a faixa foi para uma entrada que já existia (outro `id` que não
/// o novo).
pub fn note_filled_entry(filled: &mut FilledIds, new_id: &str, stored_id: &str) {
    if stored_id != new_id {
        filled.insert(stored_id.to_string());
    }
}

/// Cancelar uma importação: a entrada preenchida esvazia, a faixa criada é
/// apagada. Uma falha não impede o resto de ser desfeito.
pub fn discard_import(
    db: &LibraryDatabase,
    filled: &mut FilledIds,
    media_ids: &[String],
) -> ArgyResult<()> {
    let mut first_error = None;
    let mut created = Vec::new();
    for media_id in media_ids {
        if !filled.remove(media_id) {
            created.push(media_id.clone());
            continue;
        }
        match revert_filled_entry(db, media_id) {
            // Excluída durante a importação: não há o que desfazer.
            Ok(()) | Err(ArgyError::NotFound(_)) => {}
            Err(err) => {
                first_error.get_or_insert(err);
            }
        }
    }
    let discarded = discard_imported_tracks(db, &created);
    first_error.map_or(discarded, Err)
}

/// Desfaz o preenchimento de uma importação cancelada: apaga os arquivos e a
/// entrada volta a ficar sem áudio, nas mesmas playlists.
pub fn revert_filled_entry(db: &LibraryDatabase, media_id: &str) -> ArgyResult<()> {
    let item = db.get_media_item(media_id)?;
    db.empty_filled_entry(media_id)?;
    // Depois do banco: um arquivo que sobra é melhor que um registro quebrado.
    let _ = std::fs::remove_file(&item.file_path);
    if let Some(cover) = &item.cover_art_path {
        let _ = std::fs::remove_file(cover);
    }
    Ok(())
}

impl FilledAudio {
    pub fn from_record(record: &NewMediaItemRecord, audio_hash: &str) -> Self {
        Self {
            file_path: record.file_path.clone(),
            cover_art_path: record.cover_art_path.clone(),
            audio_format: record.audio_format,
            bitrate_kbps: record.bitrate_kbps,
            duration_seconds: record.duration_seconds,
            audio_hash: audio_hash.to_string(),
            category: record.manual_category,
        }
    }
}

impl LibraryDatabase {
    /// `false` se a entrada já não está vazia.
    pub fn fill_empty_entry(&self, media_id: &str, audio: &FilledAudio) -> ArgyResult<bool> {
        self.with_connection(|conn| {
            let changed = conn.execute(
                "UPDATE media_items SET file_path = ?2,
                     cover_art_path = COALESCE(?3, cover_art_path),
                     audio_format = ?4, bitrate_kbps = ?5, duration_seconds = ?6,
                     audio_hash = COALESCE(NULLIF(?7, ''), audio_hash),
                     category = COALESCE(?8, category),
                     is_category_manual = CASE WHEN ?8 IS NULL
                         THEN is_category_manual ELSE 1 END
                 WHERE id = ?1 AND file_path = ''",
                params![
                    media_id,
                    audio.file_path,
                    audio.cover_art_path,
                    audio.audio_format.as_str(),
                    audio.bitrate_kbps,
                    audio.duration_seconds,
                    audio.audio_hash,
                    audio.category.map(MediaCategory::as_str),
                ],
            )?;
            Ok(changed > 0)
        })
    }

    /// A capa de uma entrada que ainda espera o áudio.
    pub fn set_entry_cover(&self, media_id: &str, path: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET cover_art_path = ?2 WHERE id = ?1 AND file_path = ''",
                params![media_id, path],
            )?;
            Ok(())
        })
    }

    /// Desfaz o preenchimento; os arquivos são apagados por quem chama.
    pub fn empty_filled_entry(&self, media_id: &str) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET file_path = '', cover_art_path = NULL WHERE id = ?1",
                params![media_id],
            )?;
            Ok(())
        })
    }
}
