use std::sync::Arc;

use tauri::State;

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::playback_event_repository::PlaybackEventRecord;

#[tauri::command]
pub fn record_playback_event(
    db: State<'_, Arc<LibraryDatabase>>,
    event: PlaybackEventRecord,
) -> ArgyResult<()> {
    db.record_playback_event(&event)
}
