use rusqlite::{params, Row};

use crate::download_domain::{DownloadJobAuditEvent, DownloadJobRecord, DownloadJobStage};
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaCategory, MediaSourceProvider};

impl LibraryDatabase {
    pub fn insert_download_job(&self, job: &DownloadJobRecord) -> ArgyResult<DownloadJobRecord> {
        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO download_jobs (
                    id, source_url, source_provider, title, author, audio_format, bitrate_kbps,
                    manual_category, stage, progress_percent, temp_video_path, temp_video_bytes,
                    temp_video_deleted, status_message, cancellation_reason, result_media_id,
                    created_at_epoch_ms, updated_at_epoch_ms
                ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16, ?17, ?18)",
                params![
                    job.id,
                    job.source_url,
                    job.source_provider.as_str(),
                    job.title,
                    job.author,
                    job.audio_format.as_str(),
                    i64::from(job.bitrate_kbps),
                    job.manual_category.map(|c| c.as_str().to_string()),
                    job.stage.as_str(),
                    i64::from(job.progress_percent),
                    job.temp_video_path,
                    job.temp_video_bytes.map(|b| i64::try_from(b).unwrap_or(i64::MAX)),
                    i64::from(u8::from(job.temp_video_deleted)),
                    job.status_message,
                    job.cancellation_reason,
                    job.result_media_id,
                    job.created_at_epoch_ms,
                    job.updated_at_epoch_ms,
                ],
            )?;
            query_download_job_by_id(conn, &job.id)
        })
    }

    pub fn get_download_job(&self, job_id: &str) -> ArgyResult<DownloadJobRecord> {
        self.with_connection(|conn| query_download_job_by_id(conn, job_id))
    }

    pub fn append_download_event(
        &self,
        job_id: &str,
        stage: DownloadJobStage,
        message: &str,
        now_ms: i64,
    ) -> ArgyResult<DownloadJobAuditEvent> {
        self.with_connection(|conn| {
            conn.execute(
                "INSERT INTO download_job_events (job_id, stage, message, created_at_epoch_ms)
                 VALUES (?1, ?2, ?3, ?4)",
                params![job_id, stage.as_str(), message, now_ms],
            )?;
            let id = conn.last_insert_rowid();
            Ok(DownloadJobAuditEvent {
                id,
                job_id: job_id.to_string(),
                stage,
                message: message.to_string(),
                created_at_epoch_ms: now_ms,
            })
        })
    }

    pub fn update_download_stage(
        &self,
        job_id: &str,
        stage: DownloadJobStage,
        progress_percent: u8,
        message: &str,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs
                 SET stage = ?1, progress_percent = ?2, status_message = ?3, updated_at_epoch_ms = ?4
                 WHERE id = ?5",
                params![stage.as_str(), i64::from(progress_percent.min(100)), message, now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn record_temp_video_created(
        &self,
        job_id: &str,
        temp_path: &str,
        temp_bytes: u64,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs
                 SET temp_video_path = ?1, temp_video_bytes = ?2, temp_video_deleted = 0, updated_at_epoch_ms = ?3
                 WHERE id = ?4",
                params![temp_path, i64::try_from(temp_bytes).unwrap_or(i64::MAX), now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn record_temp_video_deleted(&self, job_id: &str, now_ms: i64) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs SET temp_video_deleted = 1, updated_at_epoch_ms = ?1 WHERE id = ?2",
                params![now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn mark_download_completed(
        &self,
        job_id: &str,
        title: &str,
        author: &str,
        media_id: &str,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs
                 SET stage = 'completed', progress_percent = 100, title = ?1, author = ?2,
                     result_media_id = ?3,
                     status_message = CASE
                         WHEN temp_video_path IS NOT NULL AND temp_video_deleted = 0
                         THEN 'Áudio salvo; o vídeo temporário não pôde ser apagado.'
                         ELSE 'Áudio salvo e vídeo temporário removido.' END,
                     updated_at_epoch_ms = ?4
                 WHERE id = ?5",
                params![title, author, media_id, now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn mark_download_cancelled(
        &self,
        job_id: &str,
        reason: &str,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs
                 SET stage = 'cancelled', cancellation_reason = ?1, status_message = ?1, updated_at_epoch_ms = ?2
                 WHERE id = ?3",
                params![reason, now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn mark_download_failed(
        &self,
        job_id: &str,
        error_message: &str,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs
                 SET stage = 'failed', status_message = ?1, updated_at_epoch_ms = ?2
                 WHERE id = ?3",
                params![error_message, now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn list_download_jobs(&self) -> ArgyResult<Vec<DownloadJobRecord>> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                "SELECT id, source_url, source_provider, title, author, audio_format, bitrate_kbps,
                        manual_category, stage, progress_percent, temp_video_path, temp_video_bytes,
                        temp_video_deleted, status_message, cancellation_reason, result_media_id,
                        created_at_epoch_ms, updated_at_epoch_ms
                 FROM download_jobs
                 ORDER BY created_at_epoch_ms DESC, id ASC",
            )?;
            let rows = stmt.query_map([], map_download_job_row)?;
            let mut jobs = Vec::new();
            for row in rows {
                jobs.push(row?);
            }
            Ok(jobs)
        })
    }

    pub fn list_download_job_events(&self, job_id: &str) -> ArgyResult<Vec<DownloadJobAuditEvent>> {
        self.with_connection(|conn| {
            let mut stmt = conn.prepare(
                "SELECT id, job_id, stage, message, created_at_epoch_ms
                 FROM download_job_events WHERE job_id = ?1 ORDER BY id ASC",
            )?;
            let rows = stmt.query_map(params![job_id], |row| {
                let stage_raw: String = row.get(2)?;
                let stage = DownloadJobStage::parse_db_value(&stage_raw).map_err(|err| {
                    rusqlite::Error::FromSqlConversionFailure(
                        0,
                        rusqlite::types::Type::Text,
                        Box::new(err),
                    )
                })?;
                Ok(DownloadJobAuditEvent {
                    id: row.get(0)?,
                    job_id: row.get(1)?,
                    stage,
                    message: row.get(3)?,
                    created_at_epoch_ms: row.get(4)?,
                })
            })?;
            let mut events = Vec::new();
            for row in rows {
                events.push(row?);
            }
            Ok(events)
        })
    }
}

fn query_download_job_by_id(
    conn: &rusqlite::Connection,
    job_id: &str,
) -> ArgyResult<DownloadJobRecord> {
    conn.query_row(
        "SELECT id, source_url, source_provider, title, author, audio_format, bitrate_kbps,
                manual_category, stage, progress_percent, temp_video_path, temp_video_bytes,
                temp_video_deleted, status_message, cancellation_reason, result_media_id,
                created_at_epoch_ms, updated_at_epoch_ms
         FROM download_jobs WHERE id = ?1",
        params![job_id],
        map_download_job_row,
    )
    .map_err(ArgyError::from)
}

fn map_download_job_row(row: &Row<'_>) -> rusqlite::Result<DownloadJobRecord> {
    let to_sql_err = |err: ArgyError| {
        rusqlite::Error::FromSqlConversionFailure(0, rusqlite::types::Type::Text, Box::new(err))
    };
    let provider_raw: String = row.get(2)?;
    let format_raw: String = row.get(5)?;
    let bitrate_raw: i64 = row.get(6)?;
    let manual_raw: Option<String> = row.get(7)?;
    let stage_raw: String = row.get(8)?;
    let progress_raw: i64 = row.get(9)?;
    let temp_bytes_raw: Option<i64> = row.get(11)?;
    let temp_deleted_raw: i64 = row.get(12)?;

    Ok(DownloadJobRecord {
        id: row.get(0)?,
        source_url: row.get(1)?,
        source_provider: MediaSourceProvider::parse_db_value(&provider_raw).map_err(to_sql_err)?,
        title: row.get(3)?,
        author: row.get(4)?,
        audio_format: AudioOutputFormat::parse_db_value(&format_raw).map_err(to_sql_err)?,
        bitrate_kbps: u16::try_from(bitrate_raw.max(0)).unwrap_or(320),
        manual_category: manual_raw
            .as_deref()
            .map(MediaCategory::parse_db_value)
            .transpose()
            .map_err(to_sql_err)?,
        stage: DownloadJobStage::parse_db_value(&stage_raw).map_err(to_sql_err)?,
        progress_percent: u8::try_from(progress_raw.clamp(0, 100)).unwrap_or(0),
        temp_video_path: row.get(10)?,
        temp_video_bytes: temp_bytes_raw.and_then(|v| u64::try_from(v.max(0)).ok()),
        temp_video_deleted: temp_deleted_raw != 0,
        status_message: row.get(13)?,
        cancellation_reason: row.get(14)?,
        result_media_id: row.get(15)?,
        created_at_epoch_ms: row.get(16)?,
        updated_at_epoch_ms: row.get(17)?,
    })
}
