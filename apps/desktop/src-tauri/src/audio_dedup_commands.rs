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
    tokio::task::spawn_blocking(move || resolve_media_hash(&db, &media_id, &hash_with_sidecar))
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao ler o áudio: {err}")))?
}

// Relê os dois arquivos antes de apagar, por isso também é assíncrono.
#[tauri::command]
pub async fn remove_duplicate_library_item(
    db: State<'_, Arc<LibraryDatabase>>,
    kept_id: String,
    duplicate_id: String,
) -> ArgyResult<u64> {
    let db = Arc::clone(&db);
    tokio::task::spawn_blocking(move || {
        remove_duplicate_media(&db, &kept_id, &duplicate_id, &hash_with_sidecar)
    })
    .await
    .map_err(|err| ArgyError::Internal(format!("Falha ao remover a cópia: {err}")))?
}

fn hash_with_sidecar(path: &Path) -> ArgyResult<String> {
    SidecarCommandDriver.compute_audio_stream_hash(path)
}
