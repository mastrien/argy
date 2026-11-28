use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use crate::download_domain::{
    detect_download_source_provider, extract_google_drive_file_id, DownloadJobRecord,
    DownloadJobStage, EnqueueDownloadRequest,
};
use crate::error::ArgyResult;
use crate::ffmpeg_args_builder::AudioConversionSpec;
use crate::google_drive_probe::{fetch_validated_google_drive_temp_video, GoogleDriveFetchOutcome};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    validate_audio_bitrate_kbps, AudioOutputFormat, MediaCategory, MediaSourceProvider,
    NewMediaItemRecord,
};
use crate::sidecar_runner::MediaToolsDriver;

static DOWNLOAD_JOB_SEQ: AtomicU64 = AtomicU64::new(1);

fn now_epoch_ms() -> i64 {
    let ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis())
        .unwrap_or(0);
    i64::try_from(ms).unwrap_or(i64::MAX)
}

fn next_id(prefix: &str) -> String {
    let seq = DOWNLOAD_JOB_SEQ.fetch_add(1, Ordering::Relaxed);
    format!("{prefix}-{}-{seq}", now_epoch_ms())
}

fn sanitize_filename(raw: &str) -> String {
    let cleaned: String = raw
        .chars()
        .map(|ch| {
            if ch.is_alphanumeric() || ch == ' ' || ch == '-' || ch == '_' {
                ch
            } else {
                '_'
            }
        })
        .collect();
    let trimmed = cleaned.trim();
    if trimmed.is_empty() {
        "argy_audio".to_string()
    } else {
        trimmed.chars().take(80).collect()
    }
}

fn cleanup_staging_and_record(
    db: &LibraryDatabase,
    job_id: &str,
    staging_dir: &Path,
    had_temp: bool,
) {
    let _ = std::fs::remove_dir_all(staging_dir);
    if had_temp {
        let now = now_epoch_ms();
        let _ = db.record_temp_video_deleted(job_id, now);
        let _ = db.append_download_event(
            job_id,
            DownloadJobStage::CleaningTempVideo,
            "Vídeo temporário apagado do disco com confirmação.",
            now,
        );
    }
}

pub async fn enqueue_download_jobs(
    db: &Arc<LibraryDatabase>,
    driver: &Arc<dyn MediaToolsDriver>,
    request: &EnqueueDownloadRequest,
) -> ArgyResult<Vec<(DownloadJobRecord, String)>> {
    let provider = detect_download_source_provider(&request.url)?;
    let settings = db.get_app_settings()?;
    let format = request
        .audio_format
        .unwrap_or(settings.default_audio_format);
    let bitrate = validate_audio_bitrate_kbps(
        request
            .bitrate_kbps
            .unwrap_or(settings.default_bitrate_kbps),
    )?;
    let now = now_epoch_ms();

    let entries = match provider {
        MediaSourceProvider::Youtube => driver.probe_youtube_entries(&request.url)?,
        MediaSourceProvider::GoogleDrive => {
            let file_id = extract_google_drive_file_id(&request.url)?;
            vec![crate::sidecar_runner::YoutubeProbedEntry {
                url: request.url.trim().to_string(),
                title: format!("Google Drive ({file_id})"),
                author: "Google Drive".to_string(),
                duration_seconds: 0,
            }]
        }
    };

    let mut queued = Vec::with_capacity(entries.len());
    for entry in entries {
        let job = DownloadJobRecord {
            id: next_id("dl"),
            source_url: entry.url.clone(),
            source_provider: provider,
            title: entry.title,
            author: entry.author,
            audio_format: format,
            bitrate_kbps: bitrate,
            manual_category: request.manual_category,
            stage: DownloadJobStage::Queued,
            progress_percent: 0,
            temp_video_path: None,
            temp_video_bytes: None,
            temp_video_deleted: false,
            status_message: "Na fila aguardando processamento.".to_string(),
            cancellation_reason: None,
            result_media_id: None,
            created_at_epoch_ms: now,
            updated_at_epoch_ms: now,
        };
        let inserted = db.insert_download_job(&job)?;
        db.append_download_event(
            &inserted.id,
            DownloadJobStage::Queued,
            "Tarefa adicionada à fila.",
            now,
        )?;
        queued.push((inserted, entry.url));
    }
    Ok(queued)
}

pub async fn process_download_job(
    db: Arc<LibraryDatabase>,
    driver: Arc<dyn MediaToolsDriver>,
    http_client: reqwest::Client,
    staging_root: PathBuf,
    job: DownloadJobRecord,
    drive_base_url_override: Option<String>,
) {
    let staging_dir = staging_root.join(&job.id);
    let mut had_temp_video = false;

    let result = execute_job_pipeline(
        &db,
        &driver,
        &http_client,
        &staging_dir,
        &job,
        drive_base_url_override.as_deref(),
        &mut had_temp_video,
    )
    .await;

    cleanup_staging_and_record(&db, &job.id, &staging_dir, had_temp_video);

    if let Err(err) = result {
        let now = now_epoch_ms();
        let msg = err.to_string();
        let _ = db.mark_download_failed(&job.id, &msg, now);
        let _ = db.append_download_event(&job.id, DownloadJobStage::Failed, &msg, now);
    }
}

async fn execute_job_pipeline(
    db: &LibraryDatabase,
    driver: &Arc<dyn MediaToolsDriver>,
    http_client: &reqwest::Client,
    staging_dir: &Path,
    job: &DownloadJobRecord,
    drive_base_url_override: Option<&str>,
    had_temp_video: &mut bool,
) -> ArgyResult<()> {
    let settings = db.get_app_settings()?;
    let now = now_epoch_ms();
    db.update_download_stage(
        &job.id,
        DownloadJobStage::ValidatingSource,
        10,
        "Validando origem...",
        now,
    )?;
    db.append_download_event(
        &job.id,
        DownloadJobStage::ValidatingSource,
        "Validando origem da mídia.",
        now,
    )?;

    let (temp_video_path, mut cover_path, title, author, duration_seconds) = match job
        .source_provider
    {
        MediaSourceProvider::Youtube => {
            db.update_download_stage(
                &job.id,
                DownloadJobStage::DownloadingTempVideo,
                25,
                "Baixando vídeo temporário do YouTube...",
                now_epoch_ms(),
            )?;
            let dl = driver.download_youtube_temp_video(&job.source_url, staging_dir)?;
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
            let final_title = if job.title == "Vídeo YouTube" {
                dl.title
            } else {
                job.title.clone()
            };
            let final_author = if job.author == "YouTube" {
                dl.author
            } else {
                job.author.clone()
            };
            (
                dl.video_path,
                dl.cover_jpg_path,
                final_title,
                final_author,
                dl.duration_seconds,
            )
        }
        MediaSourceProvider::GoogleDrive => {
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
            match fetch_validated_google_drive_temp_video(http_client, &download_url, &temp_target)
                .await?
            {
                GoogleDriveFetchOutcome::RejectedNonVideo { reason } => {
                    let cancel_now = now_epoch_ms();
                    db.mark_download_cancelled(&job.id, &reason, cancel_now)?;
                    db.append_download_event(
                        &job.id,
                        DownloadJobStage::Cancelled,
                        &reason,
                        cancel_now,
                    )?;
                    return Ok(());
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
                    let probed = driver.probe_local_video(&temp_target)?;
                    if !probed.has_video_stream {
                        let reason = "Download cancelado: o arquivo baixado do Drive não possui trilha de vídeo.".to_string();
                        db.mark_download_cancelled(&job.id, &reason, now_epoch_ms())?;
                        db.append_download_event(
                            &job.id,
                            DownloadJobStage::Cancelled,
                            &reason,
                            now_epoch_ms(),
                        )?;
                        return Ok(());
                    }
                    let clean_name = file_name.unwrap_or_else(|| job.title.clone());
                    (
                        temp_target,
                        None,
                        clean_name,
                        "Google Drive".to_string(),
                        probed.duration_seconds,
                    )
                }
            }
        }
    };

    if cover_path.is_none() {
        let extracted = staging_dir.join("cover.jpg");
        cover_path = driver.extract_frame_cover(&temp_video_path, &extracted)?;
    }

    db.update_download_stage(
        &job.id,
        DownloadJobStage::ConvertingAudio,
        70,
        "Convertendo áudio e embutindo metadados...",
        now_epoch_ms(),
    )?;
    db.append_download_event(
        &job.id,
        DownloadJobStage::ConvertingAudio,
        "Extraindo áudio com ffmpeg.",
        now_epoch_ms(),
    )?;

    let media_id = next_id("media");
    let ext = match job.audio_format {
        AudioOutputFormat::Mp3 => "mp3",
        AudioOutputFormat::M4a => "m4a",
        AudioOutputFormat::Opus => "opus",
        AudioOutputFormat::Flac => "flac",
    };
    let output_path = PathBuf::from(&settings.output_directory).join(format!(
        "{}_{}.{ext}",
        sanitize_filename(&title),
        media_id
    ));

    driver.convert_video_to_audio(&AudioConversionSpec {
        input_video_path: temp_video_path,
        output_audio_path: output_path.clone(),
        cover_jpg_path: cover_path.clone(),
        title: title.clone(),
        author: author.clone(),
        audio_format: job.audio_format,
        bitrate_kbps: job.bitrate_kbps,
    })?;

    db.insert_media_item(NewMediaItemRecord {
        id: media_id.clone(),
        title: title.clone(),
        author: author.clone(),
        source_url: job.source_url.clone(),
        source_provider: job.source_provider,
        duration_seconds,
        manual_category: job.manual_category,
        audio_format: job.audio_format,
        bitrate_kbps: job.bitrate_kbps,
        file_path: output_path.to_string_lossy().into_owned(),
        cover_art_path: cover_path.map(|p| p.to_string_lossy().into_owned()),
        created_at_epoch_ms: now_epoch_ms(),
    })?;

    let _unused_cat: Option<MediaCategory> = job.manual_category;
    let done_now = now_epoch_ms();
    db.mark_download_completed(&job.id, &title, &author, &media_id, done_now)?;
    db.append_download_event(
        &job.id,
        DownloadJobStage::Completed,
        "Áudio indexado na biblioteca SQLite.",
        done_now,
    )?;
    Ok(())
}
