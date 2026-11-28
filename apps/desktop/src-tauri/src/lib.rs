mod error;
mod library_commands;
mod library_repository;
mod media_domain;
mod playlist_repository;
mod runtime_health;
mod sqlite_schema;

use tauri::Manager;

pub use error::{ArgyError, ArgyResult};
pub use library_repository::LibraryDatabase;
pub use media_domain::{
    classify_media_category_by_duration, validate_audio_bitrate_kbps, AudioOutputFormat,
    DesktopAppSettings, MediaCategory, MediaItem, MediaLibraryFilter, MediaSourceProvider,
    NewMediaItemRecord, PlaylistSummary, UpdateAppSettingsInput,
    PODCAST_DURATION_THRESHOLD_SECONDS,
};
pub use runtime_health::{
    evaluate_runtime_health, get_desktop_runtime_health, DesktopRuntimeHealth,
};

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() -> Result<(), tauri::Error> {
    tauri::Builder::default()
        .setup(|app| {
            let app_data_dir = app.path().app_data_dir()?;
            let db_path = app_data_dir.join("argy-library.sqlite3");
            let default_output_dir = app
                .path()
                .audio_dir()
                .map(|dir| dir.join("Argy"))
                .unwrap_or_else(|_| app_data_dir.join("audio"));
            let database = LibraryDatabase::open(&db_path, &default_output_dir)
                .map_err(|err| std::io::Error::other(err.to_string()))?;
            app.manage(database);
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            get_desktop_runtime_health,
            library_commands::list_library_items,
            library_commands::set_library_item_category,
            library_commands::delete_library_item,
            library_commands::get_desktop_settings,
            library_commands::save_desktop_settings,
            library_commands::create_music_playlist,
            library_commands::list_music_playlists,
            library_commands::delete_music_playlist,
            library_commands::add_item_to_music_playlist,
            library_commands::remove_item_from_music_playlist,
            library_commands::list_music_playlist_items,
        ])
        .run(tauri::generate_context!())
}
