use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use tauri::State;

use crate::audio_entry::revert_filled_entry;
use crate::download_commands::DownloadRuntimePaths;
use crate::download_orchestrator::next_id;
use crate::download_source_stage::now_epoch_ms;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::package_export::PackageExport;
use crate::package_import::{
    discard_imported_tracks, import_package_track, preview_package, ImportTarget,
    PackageImportOutcome, PackageTrackPreview,
};
use crate::sidecar_runner::{MediaToolsDriver, SidecarCommandDriver};

/// Entradas sem áudio que uma importação preencheu nesta sessão: cancelar as
/// esvazia de novo, em vez de apagá-las.
#[derive(Default)]
pub struct FilledEntries(pub Mutex<HashSet<String>>);

impl FilledEntries {
    fn ids(&self) -> ArgyResult<std::sync::MutexGuard<'_, HashSet<String>>> {
        self.0
            .lock()
            .map_err(|_| ArgyError::Internal("Importação indisponível.".to_string()))
    }
}

/// A exportação em andamento; só uma por vez.
#[derive(Default)]
pub struct PackageExportState(pub Mutex<Option<PackageExport>>);

fn lock(
    state: &PackageExportState,
) -> ArgyResult<std::sync::MutexGuard<'_, Option<PackageExport>>> {
    state
        .0
        .lock()
        .map_err(|_| ArgyError::Internal("Exportação indisponível.".to_string()))
}

// Ler e gravar arquivos grandes não pode travar a janela.
async fn blocking<T: Send + 'static>(
    task: impl FnOnce() -> ArgyResult<T> + Send + 'static,
) -> ArgyResult<T> {
    tokio::task::spawn_blocking(task)
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha no pacote: {err}")))?
}

#[tauri::command]
pub async fn begin_music_package_export(
    state: State<'_, Arc<PackageExportState>>,
    target_path: String,
) -> ArgyResult<()> {
    let state = Arc::clone(&state);
    blocking(move || {
        let mut current = lock(&state)?;
        // Solta a anterior antes: ela pode ter o mesmo arquivo parcial.
        drop(current.take());
        *current = Some(PackageExport::begin(PathBuf::from(target_path))?);
        Ok(())
    })
    .await
}

#[tauri::command]
pub async fn add_music_package_track(
    db: State<'_, Arc<LibraryDatabase>>,
    state: State<'_, Arc<PackageExportState>>,
    media_id: String,
) -> ArgyResult<bool> {
    let db = Arc::clone(&db);
    let state = Arc::clone(&state);
    blocking(move || {
        let mut current = lock(&state)?;
        let export = current
            .as_mut()
            .ok_or_else(|| ArgyError::Internal("Nenhuma exportação em andamento.".into()))?;
        let added = export.add(&db, &media_id);
        // Depois de uma falha de escrita o zip não serve mais.
        if added.is_err() {
            drop(current.take());
        }
        added
    })
    .await
}

#[tauri::command]
pub async fn finish_music_package_export(
    state: State<'_, Arc<PackageExportState>>,
) -> ArgyResult<usize> {
    let state = Arc::clone(&state);
    blocking(move || {
        let export = lock(&state)?
            .take()
            .ok_or_else(|| ArgyError::Internal("Nenhuma exportação em andamento.".into()))?;
        export.finish(now_epoch_ms())
    })
    .await
}

// Fora da thread principal: espera a faixa em cópia soltar a trava.
#[tauri::command]
pub async fn abort_music_package_export(
    state: State<'_, Arc<PackageExportState>>,
) -> ArgyResult<()> {
    let state = Arc::clone(&state);
    blocking(move || {
        drop(lock(&state)?.take());
        Ok(())
    })
    .await
}

#[tauri::command]
pub async fn inspect_music_package(
    db: State<'_, Arc<LibraryDatabase>>,
    package_path: String,
) -> ArgyResult<Vec<PackageTrackPreview>> {
    let db = Arc::clone(&db);
    blocking(move || preview_package(&db, Path::new(&package_path))).await
}

#[tauri::command]
pub async fn import_music_package_track(
    db: State<'_, Arc<LibraryDatabase>>,
    runtime: State<'_, DownloadRuntimePaths>,
    filled: State<'_, Arc<FilledEntries>>,
    package_path: String,
    track_id: String,
) -> ArgyResult<PackageImportOutcome> {
    let db = Arc::clone(&db);
    let covers_root = runtime.covers_root.clone();
    let filled = Arc::clone(&filled);
    blocking(move || {
        let output_directory = PathBuf::from(db.get_app_settings()?.output_directory);
        let media_id = next_id("media");
        let target = ImportTarget {
            output_directory: &output_directory,
            covers_root: &covers_root,
            media_id: &media_id,
        };
        let outcome =
            import_package_track(&db, Path::new(&package_path), &track_id, &target, &|path| {
                SidecarCommandDriver.compute_audio_stream_hash(path)
            })?;
        // Outro id que não o novo: a faixa foi para uma entrada que já existia.
        if let PackageImportOutcome::Imported { media_id: stored } = &outcome {
            if stored != &media_id {
                filled.ids()?.insert(stored.clone());
            }
        }
        Ok(outcome)
    })
    .await
}

#[tauri::command]
pub async fn discard_imported_music_tracks(
    db: State<'_, Arc<LibraryDatabase>>,
    filled: State<'_, Arc<FilledEntries>>,
    media_ids: Vec<String>,
) -> ArgyResult<()> {
    let db = Arc::clone(&db);
    let filled = Arc::clone(&filled);
    blocking(move || {
        let mut created = Vec::new();
        for media_id in media_ids {
            if filled.ids()?.remove(&media_id) {
                revert_filled_entry(&db, &media_id)?;
            } else {
                created.push(media_id);
            }
        }
        discard_imported_tracks(&db, &created)
    })
    .await
}
