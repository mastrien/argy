//! Seletores de arquivo do sistema para os pacotes de música.

use tauri::{AppHandle, Manager};
use tauri_plugin_dialog::{DialogExt, FileDialogBuilder, FilePath};

use crate::error::{ArgyError, ArgyResult};

fn package_dialog(app: &AppHandle) -> FileDialogBuilder<tauri::Wry> {
    let dialog = app.dialog().file().add_filter("Pacote do Argy", &["zip"]);
    // Com janela pai o seletor fica à frente e bloqueia a janela do app.
    match app.get_webview_window("main") {
        Some(window) => dialog.set_parent(&window),
        None => dialog,
    }
}

/// `None` quando o usuário fecha o seletor.
fn chosen_path(choice: Option<FilePath>) -> ArgyResult<Option<String>> {
    choice
        .map(|file| {
            file.into_path()
                .map(|path| path.to_string_lossy().into_owned())
                .map_err(|err| ArgyError::Io(err.to_string()))
        })
        .transpose()
}

// O seletor bloqueia até o usuário responder: fora da thread principal.
async fn ask(
    pick: impl FnOnce() -> Option<FilePath> + Send + 'static,
) -> ArgyResult<Option<String>> {
    let choice = tokio::task::spawn_blocking(pick)
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha no seletor: {err}")))?;
    chosen_path(choice)
}

#[tauri::command]
pub async fn pick_music_package_target(
    app: AppHandle,
    default_name: String,
) -> ArgyResult<Option<String>> {
    ask(move || {
        package_dialog(&app)
            .set_file_name(default_name)
            .blocking_save_file()
    })
    .await
}

#[tauri::command]
pub async fn pick_music_package_source(app: AppHandle) -> ArgyResult<Option<String>> {
    ask(move || package_dialog(&app).blocking_pick_file()).await
}
