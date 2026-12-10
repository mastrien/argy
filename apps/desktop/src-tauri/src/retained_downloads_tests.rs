use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::download_domain::{DownloadJobRecord, DownloadJobStage, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::download_orchestrator_tests::FakeToolsDriver;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::MediaLibraryFilter;
use crate::retained_downloads::{
    acquire_instance_lock, discard_retained_video, reopen_retained_job, settle_downloads_at_startup,
};
use crate::sidecar_runner::MediaToolsDriver;

struct Fixture {
    root: PathBuf,
    db: Arc<LibraryDatabase>,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_retained_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        let db = Arc::new(LibraryDatabase::open_in_memory(&root.join("out")).expect("db"));
        Self { root, db }
    }

    fn staging(&self) -> PathBuf {
        self.root.join("staging")
    }

    async fn enqueue(&self) -> DownloadJobRecord {
        let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver {
            fail_convert: false,
        });
        let request = EnqueueDownloadRequest {
            url: "https://youtu.be/one".into(),
            audio_format: None,
            bitrate_kbps: None,
            manual_category: None,
        };
        let mut queued = enqueue_download_jobs(&self.db, &driver, &request)
            .await
            .expect("enqueue");
        queued.remove(0).0
    }

    async fn run(&self, job: DownloadJobRecord, fail_convert: bool) {
        process_download_job(
            Arc::clone(&self.db),
            Arc::new(FakeToolsDriver { fail_convert }),
            reqwest::Client::new(),
            self.staging(),
            self.root.join("covers"),
            job,
            None,
        )
        .await;
    }

    async fn failed_job(&self) -> DownloadJobRecord {
        let job = self.enqueue().await;
        self.run(job.clone(), true).await;
        self.job(&job.id)
    }

    fn job(&self, id: &str) -> DownloadJobRecord {
        self.db.get_download_job(id).expect("job")
    }

    fn media_count(&self) -> usize {
        self.db
            .list_media_items(MediaLibraryFilter::default())
            .expect("items")
            .len()
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn video_path(job: &DownloadJobRecord) -> &Path {
    Path::new(job.temp_video_path.as_deref().expect("temp video path"))
}

fn count_files(dir: &Path) -> usize {
    std::fs::read_dir(dir).map_or(0, |entries| entries.count())
}

#[tokio::test]
async fn retry_reuses_the_retained_video_and_only_once() {
    let fx = Fixture::new("retry");
    let failed = fx.failed_job().await;
    assert_eq!(failed.stage, DownloadJobStage::Failed);
    assert!(failed
        .status_message
        .contains("O vídeo baixado foi mantido."));
    assert!(video_path(&failed).exists());
    assert_eq!(count_files(&fx.root.join("covers")), 0);

    let reopened = reopen_retained_job(&fx.db, &fx.staging(), &failed.id)
        .expect("reopen")
        .expect("job back in queue");
    assert!(reopen_retained_job(&fx.db, &fx.staging(), &failed.id)
        .expect("second reopen")
        .is_none());
    fx.run(reopened, false).await;

    let done = fx.job(&failed.id);
    assert_eq!(done.stage, DownloadJobStage::Completed);
    assert!(done.temp_video_deleted);
    assert!(!fx.staging().join(&failed.id).exists());
    assert_eq!(fx.media_count(), 1);
    let downloads = fx
        .db
        .list_download_job_events(&failed.id)
        .expect("events")
        .iter()
        .filter(|ev| ev.stage == DownloadJobStage::DownloadingTempVideo)
        .count();
    assert_eq!(downloads, 1, "o vídeo não pode ser baixado de novo");
}

#[tokio::test]
async fn retry_reports_a_video_that_vanished_from_disk() {
    let fx = Fixture::new("vanished");
    let failed = fx.failed_job().await;
    std::fs::remove_file(video_path(&failed)).expect("remove video");

    let reopened = reopen_retained_job(&fx.db, &fx.staging(), &failed.id).expect("reopen");

    assert!(reopened.is_none());
    let job = fx.job(&failed.id);
    assert_eq!(job.stage, DownloadJobStage::Failed);
    assert!(job.temp_video_deleted);
    assert!(job.status_message.contains("não está mais no disco"));
}

#[tokio::test]
async fn discard_deletes_only_a_retained_video() {
    let fx = Fixture::new("discard");
    let queued = fx.enqueue().await;
    discard_retained_video(&fx.db, &fx.staging(), &queued.id).expect("ignored");
    assert!(!fx.job(&queued.id).temp_video_deleted);

    let failed = fx.failed_job().await;
    discard_retained_video(&fx.db, &fx.staging(), &failed.id).expect("discard");

    assert!(fx.job(&failed.id).temp_video_deleted);
    assert!(!fx.staging().join(&failed.id).exists());
}

#[tokio::test]
async fn startup_settles_interrupted_jobs_and_keeps_downloaded_videos() {
    let fx = Fixture::new("startup");
    let retained = fx.failed_job().await;
    fx.db
        .update_download_stage(&retained.id, DownloadJobStage::ConvertingAudio, 70, "x", 1)
        .expect("simulate crash");
    let queued = fx.enqueue().await;
    let partial = fx.staging().join(&queued.id);
    std::fs::create_dir_all(&partial).expect("partial dir");
    std::fs::write(partial.join("half.mp4"), b"x").expect("partial file");

    settle_downloads_at_startup(&fx.db, &fx.staging()).expect("settle");

    let kept = fx.job(&retained.id);
    assert_eq!(kept.stage, DownloadJobStage::Failed);
    assert!(!kept.temp_video_deleted && video_path(&kept).exists());
    assert_eq!(fx.job(&queued.id).stage, DownloadJobStage::Failed);
    assert!(!partial.exists());
}

#[tokio::test]
async fn startup_completes_a_job_already_indexed() {
    let fx = Fixture::new("indexed");
    let job = fx.enqueue().await;
    fx.run(job.clone(), false).await;
    fx.db
        .update_download_stage(&job.id, DownloadJobStage::CleaningTempVideo, 90, "x", 1)
        .expect("simulate crash");

    settle_downloads_at_startup(&fx.db, &fx.staging()).expect("settle");

    assert_eq!(fx.job(&job.id).stage, DownloadJobStage::Completed);
    assert_eq!(fx.media_count(), 1);
}

#[test]
fn only_one_instance_holds_the_lock() {
    let fx = Fixture::new("lock");
    let first = acquire_instance_lock(&fx.root);
    assert!(first.is_some());
    assert!(acquire_instance_lock(&fx.root).is_none());
    drop(first);
    assert!(acquire_instance_lock(&fx.root).is_some());
}
