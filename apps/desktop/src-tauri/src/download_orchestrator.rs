use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;

use crate::audio_dedup::find_duplicate_media_by_link;
use crate::audio_entry::{find_empty_entry, save_downloaded_audio, WantedAudio};
use crate::download_artifacts::{
    cleanup_staging_and_record, persist_cover_art, record_diagnostics, remove_unindexed_output,
};
use crate::download_domain::{
    detect_download_source_provider, extract_google_drive_file_id, DownloadJobRecord,
    DownloadJobStage, EnqueueDownloadRequest,
};
use crate::download_source_stage::{
    acquire_source_temp_video, inspect_drive_video, mark_retained_source, now_epoch_ms,
    SourceStageResult,
};
use crate::error::{ArgyError, ArgyResult};
use crate::ffmpeg_args_builder::AudioConversionSpec;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    validate_audio_bitrate_kbps, AudioOutputFormat, MediaItem, MediaSourceProvider,
    NewMediaItemRecord,
};
use crate::retained_downloads::{recall_retained_source, RETAINED_VIDEO_NOTE};
use crate::sidecar_runner::{MediaToolsDriver, YoutubeProbedEntry};

static DOWNLOAD_JOB_SEQ: AtomicU64 = AtomicU64::new(1);

pub(crate) fn next_id(prefix: &str) -> String {
    let seq = DOWNLOAD_JOB_SEQ.fetch_add(1, Ordering::Relaxed);
    format!("{prefix}-{}-{seq}", now_epoch_ms())
}

pub(crate) fn sanitize_filename(raw: &str) -> String {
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
        MediaSourceProvider::Youtube => {
            let driver_bg = Arc::clone(driver);
            let url_owned = request.url.clone();
            tokio::task::spawn_blocking(move || driver_bg.probe_youtube_entries(&url_owned))
                .await
                .map_err(|err| ArgyError::Internal(format!("Falha ao sondar YouTube: {err}")))??
        }
        MediaSourceProvider::GoogleDrive => {
            let file_id = extract_google_drive_file_id(&request.url)?;
            vec![YoutubeProbedEntry {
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
    covers_root: PathBuf,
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
        &covers_root,
        &job,
        drive_base_url_override.as_deref(),
        &mut had_temp_video,
    )
    .await;

    // Só um vídeo baixado por inteiro (marcado) sobrevive à falha.
    let is_retained = result.is_err() && recall_retained_source(&staging_dir).is_some();
    if !is_retained && (had_temp_video || staging_dir.exists()) {
        cleanup_staging_and_record(&db, &job.id, &staging_dir, had_temp_video);
    }

    if let Err(err) = result {
        record_diagnostics(&db, &job.id, &err);
        let now = now_epoch_ms();
        let msg = if is_retained {
            format!("{err} {RETAINED_VIDEO_NOTE}")
        } else {
            err.to_string()
        };
        let _ = db.mark_download_failed(&job.id, &msg, now);
        let _ = db.append_download_event(&job.id, DownloadJobStage::Failed, &msg, now);
    }
}

#[allow(clippy::too_many_arguments)]
async fn execute_job_pipeline(
    db: &Arc<LibraryDatabase>,
    driver: &Arc<dyn MediaToolsDriver>,
    http_client: &reqwest::Client,
    staging_dir: &Path,
    covers_root: &Path,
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

    if let Some(existing) = find_duplicate_media_by_link(db, job.source_provider, &job.source_url)?
    {
        let had_retained_temp =
            *had_temp_video || (job.temp_video_path.is_some() && !job.temp_video_deleted);
        db.link_download_result_media(&job.id, &existing.id, now_epoch_ms())?;
        if had_retained_temp || staging_dir.exists() {
            cleanup_staging_and_record(db, &job.id, staging_dir, had_retained_temp);
            *had_temp_video = false;
        }
        return complete_as_duplicate(db, job, &job.title, &job.author, &existing);
    }

    let stage = match recall_retained_source(staging_dir) {
        Some(retained) => {
            *had_temp_video = true;
            // Duração zero no Drive: a inspeção ainda não aconteceu.
            if job.source_provider == MediaSourceProvider::GoogleDrive
                && retained.duration_seconds == 0
            {
                inspect_drive_video(db, driver, job, retained).await?
            } else {
                SourceStageResult::Acquired(retained)
            }
        }
        None => {
            acquire_source_temp_video(
                db,
                driver,
                http_client,
                staging_dir,
                job,
                drive_base_url_override,
                had_temp_video,
            )
            .await?
        }
    };
    let SourceStageResult::Acquired(mut source) = stage else {
        return Ok(());
    };
    mark_retained_source(staging_dir, &source);

    if source.cover_path.is_none() {
        let extracted = staging_dir.join("cover.jpg");
        let driver_bg = Arc::clone(driver);
        let video_bg = source.temp_video_path.clone();
        source.cover_path = tokio::task::spawn_blocking(move || {
            driver_bg.extract_frame_cover(&video_bg, &extracted)
        })
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao extrair capa: {err}")))??;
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
        sanitize_filename(&source.title),
        media_id
    ));
    // A faixa que já existe sem áudio empresta título e autor às tags.
    let expected = find_empty_entry(
        db,
        &WantedAudio {
            audio_hash: None,
            source_provider: job.source_provider,
            source_url: &job.source_url,
            duration_seconds: source.duration_seconds,
        },
    )?;
    let (tag_title, tag_author) = match expected {
        Some(entry) => (entry.title, entry.author),
        None => (source.title.clone(), source.author.clone()),
    };
    let persistent_cover = persist_cover_art(source.cover_path.as_deref(), covers_root, &media_id)?;

    let driver_bg = Arc::clone(driver);
    let cover_copy = persistent_cover.clone();
    let spec = AudioConversionSpec {
        input_video_path: source.temp_video_path,
        output_audio_path: output_path.clone(),
        cover_jpg_path: source.cover_path,
        title: tag_title,
        author: tag_author,
        audio_format: job.audio_format,
        bitrate_kbps: job.bitrate_kbps,
    };
    let converted = tokio::task::spawn_blocking(move || driver_bg.convert_video_to_audio(&spec))
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao converter áudio: {err}")))
        .and_then(|result| result);
    if let Err(err) = converted {
        remove_unindexed_output(&output_path, cover_copy.as_deref());
        return Err(err);
    }

    let audio_hash = match compute_converted_audio_hash(driver, &output_path).await {
        Ok(audio_hash) => audio_hash,
        Err(err) => {
            remove_unindexed_output(&output_path, cover_copy.as_deref());
            return Err(err);
        }
    };
    // Outro download concorrente do mesmo link pode ter concluído nesse meio-tempo.
    if let Some(existing) = find_duplicate_media_by_link(db, job.source_provider, &job.source_url)?
    {
        remove_unindexed_output(&output_path, cover_copy.as_deref());
        db.link_download_result_media(&job.id, &existing.id, now_epoch_ms())?;
        cleanup_staging_and_record(db, &job.id, staging_dir, *had_temp_video);
        *had_temp_video = false;
        return complete_as_duplicate(db, job, &source.title, &source.author, &existing);
    }

    let record = NewMediaItemRecord {
        id: media_id.clone(),
        title: source.title.clone(),
        author: source.author.clone(),
        source_url: job.source_url.clone(),
        source_provider: job.source_provider,
        duration_seconds: source.duration_seconds,
        manual_category: job.manual_category,
        audio_format: job.audio_format,
        bitrate_kbps: job.bitrate_kbps,
        file_path: output_path.to_string_lossy().into_owned(),
        cover_art_path: persistent_cover,
        created_at_epoch_ms: now_epoch_ms(),
    };
    let media_id = match save_downloaded_audio(db, &job.id, record, &audio_hash) {
        Ok(media_id) => media_id,
        Err(err) => {
            remove_unindexed_output(&output_path, cover_copy.as_deref());
            return Err(err);
        }
    };

    cleanup_staging_and_record(db, &job.id, staging_dir, *had_temp_video);
    *had_temp_video = false;

    let done_now = now_epoch_ms();
    db.mark_download_completed(&job.id, &source.title, &source.author, &media_id, done_now)?;
    db.append_download_event(
        &job.id,
        DownloadJobStage::Completed,
        "Áudio indexado na biblioteca SQLite.",
        done_now,
    )?;
    Ok(())
}

/// Hash do áudio recém-convertido, mantido para Sync e pacotes `.zip`.
async fn compute_converted_audio_hash(
    driver: &Arc<dyn MediaToolsDriver>,
    output_path: &Path,
) -> ArgyResult<String> {
    let driver = Arc::clone(driver);
    let output = output_path.to_path_buf();
    // Lê o arquivo inteiro: não pode ocupar uma thread do executor.
    tokio::task::spawn_blocking(move || driver.compute_audio_stream_hash(&output))
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao ler o áudio: {err}")))?
}

fn complete_as_duplicate(
    db: &LibraryDatabase,
    job: &DownloadJobRecord,
    title: &str,
    author: &str,
    existing: &MediaItem,
) -> ArgyResult<()> {
    let now = now_epoch_ms();
    let message = format!(
        "Link já existia na biblioteca (\"{}\"); download ignorado.",
        existing.title
    );
    db.mark_download_completed(&job.id, title, author, &existing.id, now)?;
    db.update_download_stage(&job.id, DownloadJobStage::Completed, 100, &message, now)?;
    db.append_download_event(&job.id, DownloadJobStage::Completed, &message, now)?;
    Ok(())
}
