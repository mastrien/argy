use std::path::PathBuf;
use std::sync::Arc;

use tauri::State;

use crate::download_domain::{DownloadJobAuditEvent, DownloadJobRecord, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::sidecar_runner::SidecarCommandDriver;

pub struct DownloadStagingRoot(pub PathBuf);

#[tauri::command]
pub async fn enqueue_media_download(
    db: State<'_, Arc<LibraryDatabase>>,
    staging: State<'_, DownloadStagingRoot>,
    request: EnqueueDownloadRequest,
) -> ArgyResult<Vec<DownloadJobRecord>> {
    let db_arc = Arc::clone(&db);
    let driver: Arc<dyn crate::sidecar_runner::MediaToolsDriver> = Arc::new(SidecarCommandDriver);
    let queued = enqueue_download_jobs(&db_arc, &driver, &request).await?;
    let client = reqwest::Client::builder()
        .cookie_store(true)
        .redirect(reqwest::redirect::Policy::limited(10))
        .build()
        .unwrap_or_else(|_| reqwest::Client::new());

    let mut records = Vec::with_capacity(queued.len());
    for (job, _) in queued {
        records.push(job.clone());
        let db_bg = Arc::clone(&db_arc);
        let driver_bg = Arc::clone(&driver);
        let client_bg = client.clone();
        let staging_bg = staging.0.clone();
        tokio::spawn(async move {
            process_download_job(db_bg, driver_bg, client_bg, staging_bg, job, None).await;
        });
    }
    Ok(records)
}

#[tauri::command]
pub fn list_download_jobs(
    db: State<'_, Arc<LibraryDatabase>>,
) -> ArgyResult<Vec<DownloadJobRecord>> {
    db.list_download_jobs()
}

#[tauri::command]
pub fn list_download_job_events(
    db: State<'_, Arc<LibraryDatabase>>,
    job_id: String,
) -> ArgyResult<Vec<DownloadJobAuditEvent>> {
    db.list_download_job_events(&job_id)
}
