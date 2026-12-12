use std::path::Path;
use std::sync::Arc;

use tauri::State;

use crate::audio_dedup::{remove_duplicate_media, resolve_media_hash, HashedAudio};
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sidecar_runner::{MediaToolsDriver, SidecarCommandDriver};

// Assíncrono: ler um áudio longo não pode travar a janela.
#[tauri::command]
pub async fn resolve_library_audio_hash(
    db: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
) -> ArgyResult<Option<HashedAudio>> {
    let db = Arc::clone(&db);
    tokio::task::spawn_blocking(move || {
        resolve_media_hash(&db, &media_id, &|path: &Path| {
            SidecarCommandDriver.compute_audio_stream_hash(path)
        })
    })
    .await
    .map_err(|err| ArgyError::Internal(format!("Falha ao ler o áudio: {err}")))?
}

#[tauri::command]
pub fn remove_duplicate_library_item(
    db: State<'_, Arc<LibraryDatabase>>,
    kept_id: String,
    duplicate_id: String,
) -> ArgyResult<u64> {
    remove_duplicate_media(&db, &kept_id, &duplicate_id)
}
