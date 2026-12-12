use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

use crate::download_domain::{extract_google_drive_file_id, DownloadJobRecord, DownloadJobStage};
use crate::error::{ArgyError, ArgyResult};
use crate::google_drive_probe::{
    fetch_validated_google_drive_temp_video, DriveRetryPolicy, GoogleDriveFetchOutcome,
};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::MediaSourceProvider;
use crate::retained_downloads::remember_retained_source;
use crate::sidecar_runner::MediaToolsDriver;

#[derive(Debug, Serialize, Deserialize)]
pub struct AcquiredTempSource {
    pub temp_video_path: PathBuf,
    pub cover_path: Option<PathBuf>,
    pub title: String,
    pub author: String,
    pub duration_seconds: u64,
}

pub enum SourceStageResult {
    Acquired(AcquiredTempSource),
    Cancelled,
}

pub fn now_epoch_ms() -> i64 {
    let ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    i64::try_from(ms).unwrap_or(i64::MAX)
}

pub async fn acquire_source_temp_video(
    db: &LibraryDatabase,
    driver: &Arc<dyn MediaToolsDriver>,
    http_client: &reqwest::Client,
    staging_dir: &Path,
    job: &DownloadJobRecord,
    drive_base_url_override: Option<&str>,
    had_temp_video: &mut bool,
) -> ArgyResult<SourceStageResult> {
    match job.source_provider {
        MediaSourceProvider::Youtube => {
            db.update_download_stage(
                &job.id,
                DownloadJobStage::DownloadingTempVideo,
                25,
                "Baixando vídeo temporário do YouTube...",
                now_epoch_ms(),
            )?;
            let driver_bg = Arc::clone(driver);
            let url_owned = job.source_url.clone();
            let staging_owned = staging_dir.to_path_buf();
            let dl = tokio::task::spawn_blocking(move || {
                driver_bg.download_youtube_temp_video(&url_owned, &staging_owned)
            })
            .await
            .map_err(|err| ArgyError::Internal(format!("Falha no yt-dlp: {err}")))??;
            *had_temp_video = true;
            db.record_temp_video_created(
                &job.id,
                &dl.video_path.to_string_lossy(),
                dl.bytes,
                now_epoch_ms(),
            )?;
            db.append_download_event(
                &job.id,
                DownloadJobStage::DownloadingTempVideo,
                &format!("Vídeo temporário salvo ({} bytes).", dl.bytes),
                now_epoch_ms(),
            )?;
            let title = if job.title == "Vídeo YouTube" {
                dl.title
            } else {
                job.title.clone()
            };
            let author = if job.author == "YouTube" {
                dl.author
            } else {
                job.author.clone()
            };
            Ok(SourceStageResult::Acquired(AcquiredTempSource {
                temp_video_path: dl.video_path,
                cover_path: dl.cover_jpg_path,
                title,
                author,
                duration_seconds: dl.duration_seconds,
            }))
        }
        MediaSourceProvider::GoogleDrive => {
            acquire_drive_temp_video(
                db,
                driver,
                http_client,
                staging_dir,
                job,
                drive_base_url_override,
                had_temp_video,
            )
            .await
        }
    }
}

async fn acquire_drive_temp_video(
    db: &LibraryDatabase,
    driver: &Arc<dyn MediaToolsDriver>,
    http_client: &reqwest::Client,
    staging_dir: &Path,
    job: &DownloadJobRecord,
    drive_base_url_override: Option<&str>,
    had_temp_video: &mut bool,
) -> ArgyResult<SourceStageResult> {
    let file_id = extract_google_drive_file_id(&job.source_url)?;
    let download_url = match drive_base_url_override {
        Some(base) => format!("{base}/uc?export=download&id={file_id}"),
        None => format!("https://drive.google.com/uc?export=download&id={file_id}"),
    };
    let temp_target = staging_dir.join(format!("drive_{file_id}.mp4"));
    db.update_download_stage(
        &job.id,
        DownloadJobStage::DownloadingTempVideo,
        25,
        "Validando e baixando vídeo público do Drive...",
        now_epoch_ms(),
    )?;
    let note_retry = |attempt: u32, bytes: u64| {
        let message =
            format!("Conexão interrompida após {bytes} bytes. Tentativa {attempt} em andamento.");
        let stage = DownloadJobStage::DownloadingTempVideo;
        // Só informativo: uma falha aqui não pode derrubar a retomada.
        if let Err(err) = db.append_download_event(&job.id, stage, &message, now_epoch_ms()) {
            eprintln!("Retomada não registrada: {err}");
        }
    };
    let fetched = fetch_validated_google_drive_temp_video(
        http_client,
        &download_url,
        &temp_target,
        &DriveRetryPolicy::default(),
        &note_retry,
    )
    .await?;
    match fetched {
        GoogleDriveFetchOutcome::RejectedNonVideo { reason } => {
            let cancel_now = now_epoch_ms();
            db.mark_download_cancelled(&job.id, &reason, cancel_now)?;
            db.append_download_event(&job.id, DownloadJobStage::Cancelled, &reason, cancel_now)?;
            Ok(SourceStageResult::Cancelled)
        }
        GoogleDriveFetchOutcome::DownloadedVideo {
            file_name,
            bytes_written,
            confirmed_virus_scan,
        } => {
            *had_temp_video = true;
            db.record_temp_video_created(
                &job.id,
                &temp_target.to_string_lossy(),
                bytes_written,
                now_epoch_ms(),
            )?;
            let msg = if confirmed_virus_scan {
                format!("Vídeo temporário salvo após confirmação de vírus ({bytes_written} bytes).")
            } else {
                format!("Vídeo temporário salvo ({bytes_written} bytes).")
            };
            db.append_download_event(
                &job.id,
                DownloadJobStage::DownloadingTempVideo,
                &msg,
                now_epoch_ms(),
            )?;
            let source = AcquiredTempSource {
                temp_video_path: temp_target,
                cover_path: None,
                title: file_name.unwrap_or_else(|| job.title.clone()),
                author: "Google Drive".to_string(),
                duration_seconds: 0,
            };
            // Marcado antes da inspeção: se o ffprobe falhar, o vídeo continua útil.
            mark_retained_source(staging_dir, &source);
            inspect_drive_video(db, driver, job, source).await
        }
    }
}

/// Sem a marca o download segue, só não poderá ser reaproveitado.
pub fn mark_retained_source(staging_dir: &Path, source: &AcquiredTempSource) {
    if let Err(err) = remember_retained_source(staging_dir, source) {
        eprintln!("Vídeo não marcado para nova tentativa: {err}");
    }
}

/// Confirma a trilha de vídeo e mede a duração, que decide a categoria.
pub async fn inspect_drive_video(
    db: &LibraryDatabase,
    driver: &Arc<dyn MediaToolsDriver>,
    job: &DownloadJobRecord,
    mut source: AcquiredTempSource,
) -> ArgyResult<SourceStageResult> {
    let driver_bg = Arc::clone(driver);
    let target_bg = source.temp_video_path.clone();
    let probed = tokio::task::spawn_blocking(move || driver_bg.probe_local_video(&target_bg))
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha no ffprobe: {err}")))??;
    if !probed.has_video_stream {
        let reason = "Download cancelado: o arquivo baixado do Drive não possui trilha de vídeo.";
        db.mark_download_cancelled(&job.id, reason, now_epoch_ms())?;
        db.append_download_event(&job.id, DownloadJobStage::Cancelled, reason, now_epoch_ms())?;
        return Ok(SourceStageResult::Cancelled);
    }
    source.duration_seconds = probed.duration_seconds;
    Ok(SourceStageResult::Acquired(source))
}
