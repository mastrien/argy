use std::sync::Arc;

use tauri::State;

use crate::audio_dedup::{
    remove_duplicate_media_by_link, resolve_media_source_info, MediaSourceDuplicateInfo,
};
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;

#[tauri::command]
pub async fn resolve_library_source_info(
    db: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
) -> ArgyResult<Option<MediaSourceDuplicateInfo>> {
    let db = Arc::clone(&db);
    tokio::task::spawn_blocking(move || resolve_media_source_info(&db, &media_id))
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao verificar a faixa: {err}")))?
}

#[tauri::command]
pub async fn remove_duplicate_library_item(
    db: State<'_, Arc<LibraryDatabase>>,
    kept_id: String,
    duplicate_id: String,
) -> ArgyResult<u64> {
    let db = Arc::clone(&db);
    tokio::task::spawn_blocking(move || {
        remove_duplicate_media_by_link(&db, &kept_id, &duplicate_id)
    })
    .await
    .map_err(|err| ArgyError::Internal(format!("Falha ao remover a cópia: {err}")))?
}
