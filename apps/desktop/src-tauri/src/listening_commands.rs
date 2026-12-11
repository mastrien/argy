use std::sync::Arc;

use tauri::State;

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::listening_repository::ListeningRecord;

#[tauri::command]
pub fn add_listening_time(
    db: State<'_, Arc<LibraryDatabase>>,
    record: ListeningRecord,
) -> ArgyResult<()> {
    db.add_listening_time(&record)
}

#[tauri::command]
pub fn list_listening_time(
    db: State<'_, Arc<LibraryDatabase>>,
    first_day: Option<String>,
) -> ArgyResult<Vec<ListeningRecord>> {
    db.list_listening_time(first_day.as_deref())
}

#[tauri::command]
pub fn clear_listening_time(db: State<'_, Arc<LibraryDatabase>>) -> ArgyResult<()> {
    db.clear_listening_time()
}
