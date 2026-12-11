use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use tauri::{AppHandle, Manager, State};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    DesktopAppSettings, MediaCategory, MediaItem, MediaLibraryFilter, PlaylistSummary,
    UpdateAppSettingsInput,
};
use crate::media_metadata::{edit_media_metadata, MediaMetadataEdit, MetadataEditLocks};
use crate::media_padding::PlaybackPadding;
use crate::sidecar_runner::rewrite_audio_tags;

static PLAYLIST_ID_SEQUENCE: AtomicU64 = AtomicU64::new(1);

fn current_epoch_ms() -> i64 {
    let millis = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    i64::try_from(millis).unwrap_or(i64::MAX)
}

#[tauri::command]
pub fn list_library_items(
    db: State<'_, Arc<LibraryDatabase>>,
    filter: Option<MediaLibraryFilter>,
) -> ArgyResult<Vec<MediaItem>> {
    db.list_media_items(filter.unwrap_or_default())
}

#[tauri::command]
pub fn set_library_item_category(
    db: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
    category: MediaCategory,
) -> ArgyResult<MediaItem> {
    db.update_media_category(&media_id, category)
}

// Assíncrono: regravar um áudio longo não pode travar a janela.
#[tauri::command]
pub async fn update_library_item_metadata(
    db: State<'_, Arc<LibraryDatabase>>,
    locks: State<'_, Arc<MetadataEditLocks>>,
    media_id: String,
    title: String,
    author: String,
    playback_start_seconds: u64,
    playback_end_seconds: Option<u64>,
) -> ArgyResult<MediaItem> {
    let edit = MediaMetadataEdit {
        title,
        author,
        padding: PlaybackPadding {
            start_seconds: playback_start_seconds,
            end_seconds: playback_end_seconds,
        },
    };
    let db = Arc::clone(&db);
    let locks = Arc::clone(&locks);
    tokio::task::spawn_blocking(move || {
        edit_media_metadata(&db, &locks, &media_id, &edit, rewrite_audio_tags)
    })
    .await
    .map_err(|err| ArgyError::Internal(format!("Falha ao editar a faixa: {err}")))?
}

#[tauri::command]
pub fn delete_library_item(
    db: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
) -> ArgyResult<()> {
    db.delete_media_item(&media_id)
}

#[tauri::command]
pub fn get_desktop_settings(db: State<'_, Arc<LibraryDatabase>>) -> ArgyResult<DesktopAppSettings> {
    db.get_app_settings()
}

#[tauri::command]
pub fn save_desktop_settings(
    app: AppHandle,
    db: State<'_, Arc<LibraryDatabase>>,
    input: UpdateAppSettingsInput,
) -> ArgyResult<DesktopAppSettings> {
    let updated = db.update_app_settings(input)?;
    app.asset_protocol_scope()
        .allow_directory(Path::new(&updated.output_directory), true)
        .map_err(|err| ArgyError::Io(err.to_string()))?;
    Ok(updated)
}

#[tauri::command]
pub fn save_media_playback_position(
    db: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
    position_seconds: u64,
) -> ArgyResult<MediaItem> {
    db.update_media_playback_position(&media_id, position_seconds)
}

#[tauri::command]
pub fn create_music_playlist(
    db: State<'_, Arc<LibraryDatabase>>,
    name: String,
) -> ArgyResult<PlaylistSummary> {
    let now_ms = current_epoch_ms();
    let seq = PLAYLIST_ID_SEQUENCE.fetch_add(1, Ordering::Relaxed);
    let playlist_id = format!("pl-{now_ms}-{seq}");
    db.create_playlist(&playlist_id, &name, now_ms)
}

#[tauri::command]
pub fn list_music_playlists(
    db: State<'_, Arc<LibraryDatabase>>,
) -> ArgyResult<Vec<PlaylistSummary>> {
    db.list_playlists()
}

#[tauri::command]
pub fn delete_music_playlist(
    db: State<'_, Arc<LibraryDatabase>>,
    playlist_id: String,
) -> ArgyResult<()> {
    db.delete_playlist(&playlist_id)
}

#[tauri::command]
pub fn add_item_to_music_playlist(
    db: State<'_, Arc<LibraryDatabase>>,
    playlist_id: String,
    media_id: String,
) -> ArgyResult<()> {
    db.add_track_to_playlist(&playlist_id, &media_id)
}

#[tauri::command]
pub fn add_items_to_music_playlist(
    db: State<'_, Arc<LibraryDatabase>>,
    playlist_id: String,
    media_ids: Vec<String>,
) -> ArgyResult<()> {
    db.add_tracks_to_playlist(&playlist_id, &media_ids)
}

#[tauri::command]
pub fn remove_item_from_music_playlist(
    db: State<'_, Arc<LibraryDatabase>>,
    playlist_id: String,
    media_id: String,
) -> ArgyResult<()> {
    db.remove_track_from_playlist(&playlist_id, &media_id)
}

#[tauri::command]
pub fn list_music_playlist_items(
    db: State<'_, Arc<LibraryDatabase>>,
    playlist_id: String,
) -> ArgyResult<Vec<MediaItem>> {
    db.list_playlist_tracks(&playlist_id)
}
