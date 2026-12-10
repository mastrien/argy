use rusqlite::params;

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;

impl LibraryDatabase {
    pub fn link_download_result_media(
        &self,
        job_id: &str,
        media_id: &str,
        now_ms: i64,
    ) -> ArgyResult<()> {
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs SET result_media_id = ?1, updated_at_epoch_ms = ?2
                 WHERE id = ?3",
                params![media_id, now_ms, job_id],
            )?;
            Ok(())
        })
    }

    pub fn claim_retained_job_for_retry(&self, job_id: &str, now_ms: i64) -> ArgyResult<bool> {
        self.update_retained_job(
            "UPDATE download_jobs
             SET stage = 'queued', progress_percent = 0,
                 status_message = 'Na fila aguardando processamento.', updated_at_epoch_ms = ?1
             WHERE id = ?2 AND stage = 'failed'
               AND temp_video_path IS NOT NULL AND temp_video_deleted = 0",
            job_id,
            now_ms,
        )
    }

    pub fn claim_retained_video_for_discard(&self, job_id: &str, now_ms: i64) -> ArgyResult<bool> {
        self.update_retained_job(
            "UPDATE download_jobs SET temp_video_deleted = 1, updated_at_epoch_ms = ?1
             WHERE id = ?2 AND stage = 'failed'
               AND temp_video_path IS NOT NULL AND temp_video_deleted = 0",
            job_id,
            now_ms,
        )
    }

    pub fn release_retained_video(&self, job_id: &str, now_ms: i64) -> ArgyResult<bool> {
        self.update_retained_job(
            "UPDATE download_jobs SET temp_video_deleted = 0, updated_at_epoch_ms = ?1
             WHERE id = ?2",
            job_id,
            now_ms,
        )
    }

    fn update_retained_job(&self, sql: &str, job_id: &str, now_ms: i64) -> ArgyResult<bool> {
        self.with_connection(|conn| Ok(conn.execute(sql, params![now_ms, job_id])? == 1))
    }
}
