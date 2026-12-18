mod audio_dedup;
mod audio_dedup_commands;
#[cfg(test)]
mod audio_dedup_pipeline_tests;
#[cfg(test)]
mod audio_dedup_tests;
mod audio_entry;
#[cfg(test)]
mod audio_entry_tests;
mod download_artifacts;
mod download_commands;
mod download_domain;
mod download_orchestrator;
#[cfg(test)]
mod download_orchestrator_tests;
mod download_repository;
mod download_retention_repository;
mod download_source_stage;
mod drive_confirmation;
mod error;
mod ffmpeg_args_builder;
mod google_drive_probe;
#[cfg(test)]
mod google_drive_probe_tests;
mod library_commands;
mod library_repository;
mod listening_commands;
mod listening_repository;
mod media_domain;
mod media_metadata;
#[cfg(test)]
mod media_metadata_tests;
mod media_padding;
mod package_commands;
mod package_dialogs;
mod package_export;
mod package_import;
mod package_manifest;
#[cfg(test)]
mod package_security_tests;
#[cfg(test)]
mod package_tests;
mod package_zip;
mod playback_event_commands;
mod playback_event_repository;
mod playback_repository;
mod playlist_repository;
mod quiet_command;
mod retained_downloads;
#[cfg(test)]
mod retained_downloads_fault_tests;
#[cfg(test)]
mod retained_downloads_tests;
mod runtime_health;
mod sidecar_runner;
mod sqlite_schema;
mod sync_commands;
#[cfg(test)]
mod sync_entry_tests;
mod sync_http;
mod sync_listening;
mod sync_media;
mod sync_media_routes;
mod sync_pairing;
mod sync_protocol;
#[cfg(test)]
mod sync_recovery_tests;
mod sync_repository;
mod sync_requests;
mod sync_server;
#[cfg(test)]
mod sync_server_tests;
#[cfg(test)]
mod sync_tests;
mod sync_upload;
#[cfg(test)]
mod sync_upload_tests;
mod yt_dlp_diagnostics;
mod yt_dlp_release;
mod yt_dlp_runner;
mod yt_dlp_update;
#[cfg(test)]
mod yt_dlp_update_tests;

use std::sync::Arc;
use tauri::{Emitter, Manager};

pub use download_domain::{
    detect_download_source_provider, extract_google_drive_file_id, has_video_container_signature,
    is_video_mime_type, DownloadJobAuditEvent, DownloadJobRecord, DownloadJobStage,
    EnqueueDownloadRequest,
};
pub use error::{ArgyError, ArgyResult};
pub use library_repository::LibraryDatabase;
pub use media_domain::{
    classify_media_category_by_duration, validate_audio_bitrate_kbps, AccentColor,
    AudioOutputFormat, DesktopAppSettings, MediaCategory, MediaItem, MediaLibraryFilter,
    MediaSourceProvider, NewMediaItemRecord, PlaylistSummary, UpdateAppSettingsInput,
    PODCAST_DURATION_THRESHOLD_SECONDS,
};
pub use runtime_health::{
    evaluate_runtime_health, get_desktop_runtime_health, DesktopRuntimeHealth,
};

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() -> Result<(), tauri::Error> {
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            #[cfg(desktop)]
            {
                app.handle().plugin(tauri_plugin_process::init())?;
                app.handle()
                    .plugin(tauri_plugin_updater::Builder::new().build())?;
            }
            let app_data_dir = app.path().app_data_dir()?;
            let db_path = app_data_dir.join("argy-library.sqlite3");
            let staging_root = app_data_dir.join("tmp-downloads");
            let covers_root = app_data_dir.join("covers");
            let default_output_dir = app
                .path()
                .audio_dir()
                .map(|dir| dir.join("Argy"))
                .unwrap_or_else(|_| app_data_dir.join("audio"));
            let database = Arc::new(
                LibraryDatabase::open(&db_path, &default_output_dir)
                    .map_err(|err| std::io::Error::other(err.to_string()))?,
            );
            let settings = database
                .get_app_settings()
                .map_err(|err| std::io::Error::other(err.to_string()))?;
            std::fs::create_dir_all(&covers_root)?;
            let asset_scope = app.asset_protocol_scope();
            asset_scope.allow_directory(&covers_root, true)?;
            asset_scope.allow_directory(&default_output_dir, true)?;
            asset_scope.allow_directory(std::path::Path::new(&settings.output_directory), true)?;
            if let Ok(existing_items) = database.list_media_items(MediaLibraryFilter::default()) {
                for item in existing_items {
                    let _ = asset_scope.allow_file(std::path::Path::new(&item.file_path));
                    if let Some(cover) = &item.cover_art_path {
                        let _ = asset_scope.allow_file(std::path::Path::new(cover));
                    }
                }
            }
            let managed_yt_dlp = yt_dlp_update::managed_yt_dlp_path(&app_data_dir);
            let instance_lock = retained_downloads::hold_instance_lock(&app_data_dir, || {
                yt_dlp_update::remove_orphan_downloads(&managed_yt_dlp);
                if let Err(err) =
                    retained_downloads::settle_downloads_at_startup(&database, &staging_root)
                {
                    eprintln!("Downloads interrompidos não foram acertados: {err}");
                }
                // Também só na primeira janela: outra pode estar recebendo.
                if let Err(err) = sync_upload::settle_interrupted_uploads(&database, &covers_root) {
                    eprintln!("Envios interrompidos não foram acertados: {err}");
                }
                package_import::remove_import_leftovers(std::path::Path::new(
                    &settings.output_directory,
                ));
            });
            match instance_lock {
                Ok(lock) => {
                    app.manage(lock);
                }
                Err(err) => eprintln!("Trava de instância indisponível: {err}"),
            }
            let sync = Arc::new(sync_commands::SyncService::new(
                Arc::clone(&database),
                std::net::Ipv4Addr::UNSPECIFIED,
                covers_root.clone(),
                {
                    let handle = app.handle().clone();
                    // A interface recarrega quando o celular muda a biblioteca.
                    Arc::new(move || {
                        let _ = handle.emit("sync-applied", ());
                    })
                },
            ));
            if let Err(err) = sync.resume() {
                eprintln!("Sincronização não foi ligada: {err}");
            }
            app.manage(sync);
            app.manage(database);
            let _ = sidecar_runner::MANAGED_YT_DLP.set(managed_yt_dlp.clone());
            let updater = Arc::new(yt_dlp_update::YtDlpUpdater::new(
                yt_dlp_update::release_client()
                    .map_err(|err| std::io::Error::other(err.to_string()))?,
                yt_dlp_release::LATEST_RELEASE_URL,
                managed_yt_dlp,
                yt_dlp_update::UpdaterHost {
                    current_binary: Box::new(|| sidecar_runner::resolve_executable("yt-dlp").ok()),
                    clock: Box::new(download_source_stage::now_epoch_ms),
                    can_run: Box::new(yt_dlp_update::runs_on_this_machine),
                    in_use: &yt_dlp_runner::YT_DLP_IN_USE,
                },
            ));
            app.manage(Arc::clone(&updater));
            // Em segundo plano: a abertura do app não espera a rede.
            tauri::async_runtime::spawn(async move {
                updater.ensure_current(yt_dlp_update::MAX_UPDATE_WAIT).await;
            });
            app.manage(Arc::new(package_commands::PackageExportState::default()));
            app.manage(Arc::new(package_commands::FilledEntries::default()));
            app.manage(Arc::new(media_metadata::MetadataEditLocks::default()));
            app.manage(download_commands::DownloadRuntimePaths {
                staging_root,
                covers_root,
                concurrency_limiter: Arc::new(tokio::sync::Semaphore::new(2)),
            });
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            get_desktop_runtime_health,
            library_commands::list_library_items,
            library_commands::set_library_item_category,
            library_commands::delete_library_item,
            audio_dedup_commands::resolve_library_source_info,
            audio_dedup_commands::remove_duplicate_library_item,
            library_commands::update_library_item_metadata,
            library_commands::get_desktop_settings,
            library_commands::save_desktop_settings,
            library_commands::save_media_playback_position,
            library_commands::create_music_playlist,
            library_commands::list_music_playlists,
            library_commands::delete_music_playlist,
            library_commands::add_item_to_music_playlist,
            library_commands::add_items_to_music_playlist,
            library_commands::remove_item_from_music_playlist,
            library_commands::list_music_playlist_items,
            download_commands::enqueue_media_download,
            download_commands::list_download_jobs,
            download_commands::list_download_job_events,
            download_commands::retry_media_download,
            download_commands::discard_download_temp_video,
            sync_commands::get_sync_status,
            sync_commands::set_sync_enabled,
            sync_commands::reset_sync_pairing,
            sync_commands::get_peer_overview,
            sync_commands::request_peer_track,
            sync_commands::forget_peer_request,
            listening_commands::add_listening_time,
            listening_commands::list_listening_time,
            listening_commands::clear_listening_time,
            playback_event_commands::record_playback_event,
            package_commands::begin_music_package_export,
            package_commands::add_music_package_track,
            package_commands::finish_music_package_export,
            package_commands::abort_music_package_export,
            package_commands::inspect_music_package,
            package_commands::import_music_package_track,
            package_commands::discard_imported_music_tracks,
            package_dialogs::pick_music_package_target,
            package_dialogs::pick_music_package_source,
        ])
        .run(tauri::generate_context!())
}
