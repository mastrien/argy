//! Arquivos que o pipeline cria e precisa limpar ou preservar.

use std::path::Path;

use crate::download_domain::DownloadJobStage;
use crate::download_source_stage::now_epoch_ms;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::retained_downloads::remove_staging;

pub fn cleanup_staging_and_record(
    db: &LibraryDatabase,
    job_id: &str,
    staging_dir: &Path,
    had_temp: bool,
) {
    // Só confirma a exclusão que de fato aconteceu.
    let removal = remove_staging(staging_dir);
    if !had_temp {
        return;
    }
    let now = now_epoch_ms();
    let message = match removal {
        Ok(()) => {
            let _ = db.record_temp_video_deleted(job_id, now);
            "Vídeo temporário apagado do disco com confirmação.".to_string()
        }
        Err(err) => format!("Falha ao apagar o vídeo temporário: {err}"),
    };
    let _ = db.append_download_event(job_id, DownloadJobStage::CleaningTempVideo, &message, now);
}

pub fn persist_cover_art(
    staging_cover: Option<&Path>,
    covers_root: &Path,
    media_id: &str,
) -> ArgyResult<Option<String>> {
    let Some(src_cover) = staging_cover.filter(|p| p.exists()) else {
        return Ok(None);
    };
    std::fs::create_dir_all(covers_root)?;
    let ext = src_cover
        .extension()
        .and_then(|e| e.to_str())
        .map(str::to_ascii_lowercase)
        .filter(|e| matches!(e.as_str(), "jpg" | "jpeg" | "png" | "webp"))
        .unwrap_or_else(|| "jpg".to_string());
    let dest = covers_root.join(format!("{media_id}.{ext}"));
    std::fs::copy(src_cover, &dest)?;
    Ok(Some(dest.to_string_lossy().into_owned()))
}

/// Uma tentativa que não indexou não deixa áudio ou capa fora da biblioteca.
pub fn remove_unindexed_output(output_path: &Path, cover_path: Option<&str>) {
    let _ = std::fs::remove_file(output_path);
    if let Some(cover) = cover_path {
        let _ = std::fs::remove_file(cover);
    }
}

/// A saída relevante de uma ferramenta que falhou fica no histórico do job.
pub fn record_diagnostics(db: &LibraryDatabase, job_id: &str, error: &ArgyError) {
    let ArgyError::ToolFailed { diagnostics, .. } = error else {
        return;
    };
    if diagnostics.is_empty() {
        return;
    }
    let message = format!("Diagnóstico:\n{}", diagnostics.join("\n"));
    let stage = DownloadJobStage::Failed;
    if let Err(err) = db.append_download_event(job_id, stage, &message, now_epoch_ms()) {
        eprintln!("Diagnóstico não registrado: {err}");
    }
}
