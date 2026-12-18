use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;

use crate::download_domain::{DownloadJobStage, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::error::{ArgyError, ArgyResult};
use crate::ffmpeg_args_builder::AudioConversionSpec;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};
use crate::retained_downloads::reopen_retained_job;
use crate::sidecar_runner::{
    DownloadedTempVideo, MediaToolsDriver, ProbedLocalVideo, YoutubeProbedEntry,
};

struct PipelineFixture {
    root: PathBuf,
    db: Arc<LibraryDatabase>,
}

impl PipelineFixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_dedup_pipe_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = Arc::new(LibraryDatabase::open_in_memory(&root.join("out")).expect("db"));
        Self { root, db }
    }

    fn ids(&self) -> Vec<String> {
        let mut ids: Vec<String> = self
            .db
            .list_media_items(Default::default())
            .expect("items")
            .into_iter()
            .map(|item| item.id)
            .collect();
        ids.sort();
        ids
    }

    async fn run_job(
        &self,
        driver: Arc<CountingToolsDriver>,
        url: &str,
        audio_format: Option<AudioOutputFormat>,
    ) -> String {
        let req = EnqueueDownloadRequest {
            url: url.into(),
            audio_format,
            bitrate_kbps: None,
            manual_category: None,
        };
        let queued = enqueue_download_jobs(
            &self.db,
            &(driver.clone() as Arc<dyn MediaToolsDriver>),
            &req,
        )
        .await
        .expect("enqueue");
        let job_id = queued[0].0.id.clone();
        process_download_job(
            Arc::clone(&self.db),
            driver,
            reqwest::Client::new(),
            self.root.join("staging"),
            self.root.join("covers"),
            queued[0].0.clone(),
            None,
        )
        .await;
        job_id
    }
}

impl Drop for PipelineFixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

struct CountingToolsDriver {
    probed_url: String,
    fail_convert: bool,
    on_convert: Option<Box<dyn Fn() + Send + Sync>>,
    downloads: AtomicUsize,
    conversions: AtomicUsize,
}

impl CountingToolsDriver {
    fn new(probed_url: &str) -> Self {
        Self {
            probed_url: probed_url.to_string(),
            fail_convert: false,
            on_convert: None,
            downloads: AtomicUsize::new(0),
            conversions: AtomicUsize::new(0),
        }
    }
}

impl MediaToolsDriver for CountingToolsDriver {
    fn probe_youtube_entries(&self, _url: &str) -> ArgyResult<Vec<YoutubeProbedEntry>> {
        Ok(vec![YoutubeProbedEntry {
            url: self.probed_url.clone(),
            title: "Faixa".into(),
            author: "Autor".into(),
            duration_seconds: 180,
        }])
    }

    fn download_youtube_temp_video(
        &self,
        _video_url: &str,
        staging_dir: &Path,
    ) -> ArgyResult<DownloadedTempVideo> {
        self.downloads.fetch_add(1, Ordering::SeqCst);
        std::fs::create_dir_all(staging_dir)?;
        let temp_file = staging_dir.join("temp_video.mp4");
        std::fs::write(&temp_file, b"video")?;
        Ok(DownloadedTempVideo {
            video_path: temp_file,
            cover_jpg_path: None,
            bytes: 5,
            title: "Faixa".into(),
            author: "Autor".into(),
            duration_seconds: 180,
        })
    }

    fn probe_local_video(&self, _video_path: &Path) -> ArgyResult<ProbedLocalVideo> {
        Ok(ProbedLocalVideo {
            has_video_stream: true,
            duration_seconds: 180,
        })
    }

    fn compute_audio_stream_hash(&self, audio_path: &Path) -> ArgyResult<String> {
        Ok(std::fs::read_to_string(audio_path)?)
    }

    fn extract_frame_cover(&self, _v: &Path, cover_jpg: &Path) -> ArgyResult<Option<PathBuf>> {
        std::fs::write(cover_jpg, b"jpg")?;
        Ok(Some(cover_jpg.to_path_buf()))
    }

    fn convert_video_to_audio(&self, spec: &AudioConversionSpec) -> ArgyResult<()> {
        self.conversions.fetch_add(1, Ordering::SeqCst);
        if let Some(callback) = &self.on_convert {
            callback();
        }
        if let Some(parent) = spec.output_audio_path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        std::fs::write(&spec.output_audio_path, spec.title.as_bytes())?;
        if self.fail_convert {
            return Err(ArgyError::Internal("ffmpeg exit 1".into()));
        }
        Ok(())
    }
}

#[tokio::test]
async fn a_download_of_known_link_skips_before_downloading_or_converting() {
    let fx = PipelineFixture::new("link");
    let first_driver = Arc::new(CountingToolsDriver::new(
        "https://youtu.be/dQw4w9WgXcQ?si=1",
    ));
    let first_id = fx
        .run_job(
            first_driver.clone(),
            "https://youtu.be/dQw4w9WgXcQ?si=1",
            None,
        )
        .await;

    let playlist_url = "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&index=3";
    let second_driver = Arc::new(CountingToolsDriver::new(playlist_url));
    let second_id = fx
        .run_job(
            second_driver.clone(),
            playlist_url,
            Some(AudioOutputFormat::Flac),
        )
        .await;

    let first = fx.db.get_download_job(&first_id).expect("first");
    let second = fx.db.get_download_job(&second_id).expect("second");
    assert_eq!(second.stage, DownloadJobStage::Completed);
    assert_eq!(second.result_media_id, first.result_media_id);
    assert!(second.status_message.contains("já existia"));
    assert_eq!(first_driver.downloads.load(Ordering::SeqCst), 1);
    assert_eq!(first_driver.conversions.load(Ordering::SeqCst), 1);
    assert_eq!(second_driver.downloads.load(Ordering::SeqCst), 0);
    assert_eq!(second_driver.conversions.load(Ordering::SeqCst), 0);
    let kept = first.result_media_id.as_deref().expect("media");
    assert_eq!(
        fx.db.get_audio_hash(kept).expect("hash").as_deref(),
        Some("Faixa"),
        "hash real continua gravado para Sync e pacotes"
    );
    assert_eq!(fx.ids().len(), 1);
}

#[tokio::test]
async fn a_download_still_fills_an_empty_sync_entry_with_canonical_link() {
    let fx = PipelineFixture::new("fill_empty");
    fx.db
        .insert_media_item(NewMediaItemRecord {
            id: "from-phone".into(),
            title: "Do Celular".into(),
            author: "Autor".into(),
            source_url: "https://www.youtube.com/watch?v=syncVid1".into(),
            source_provider: MediaSourceProvider::Youtube,
            duration_seconds: 180,
            manual_category: None,
            audio_format: AudioOutputFormat::Mp3,
            bitrate_kbps: 320,
            file_path: String::new(),
            cover_art_path: None,
            created_at_epoch_ms: 1,
        })
        .expect("insert empty");

    let driver = Arc::new(CountingToolsDriver::new("https://youtu.be/syncVid1?si=abc"));
    let job_id = fx
        .run_job(driver.clone(), "https://youtu.be/syncVid1?si=abc", None)
        .await;

    let job = fx.db.get_download_job(&job_id).expect("job");
    assert_eq!(job.stage, DownloadJobStage::Completed);
    assert_eq!(job.result_media_id.as_deref(), Some("from-phone"));
    assert_eq!(driver.downloads.load(Ordering::SeqCst), 1);
    assert_eq!(fx.ids(), ["from-phone"]);
    assert!(!fx
        .db
        .get_media_item("from-phone")
        .expect("item")
        .file_path
        .is_empty());
}

#[tokio::test]
async fn retrying_a_retained_video_for_now_duplicate_link_confirms_temp_deletion() {
    let fx = PipelineFixture::new("retained_dup");
    let staging = fx.root.join("staging");
    let failing = Arc::new(CountingToolsDriver {
        fail_convert: true,
        ..CountingToolsDriver::new("https://youtu.be/retVid1?si=1")
    });
    let job1_id = fx
        .run_job(failing, "https://youtu.be/retVid1?si=1", None)
        .await;
    assert!(
        !fx.db
            .get_download_job(&job1_id)
            .expect("j1")
            .temp_video_deleted
    );
    assert!(staging.join(&job1_id).exists());

    // Antes do retry, outro job conclui o mesmo link canônico.
    let succeeding = Arc::new(CountingToolsDriver::new(
        "https://www.youtube.com/watch?v=retVid1&list=PL1",
    ));
    let job2_id = fx
        .run_job(succeeding.clone(), "https://youtu.be/retVid1?si=1", None)
        .await;

    let reopened = reopen_retained_job(&fx.db, &staging, &job1_id)
        .expect("reopen")
        .expect("retained job");
    process_download_job(
        Arc::clone(&fx.db),
        succeeding,
        reqwest::Client::new(),
        staging.clone(),
        fx.root.join("covers"),
        reopened,
        None,
    )
    .await;

    let retried = fx.db.get_download_job(&job1_id).expect("retried");
    let winner = fx.db.get_download_job(&job2_id).expect("winner");
    assert_eq!(retried.stage, DownloadJobStage::Completed);
    assert_eq!(retried.result_media_id, winner.result_media_id);
    assert!(retried.temp_video_deleted);
    assert!(!staging.join(&job1_id).exists());
    let events = fx.db.list_download_job_events(&job1_id).expect("events");
    assert!(events
        .iter()
        .any(|ev| ev.stage == DownloadJobStage::CleaningTempVideo));
}

#[tokio::test]
async fn a_concurrent_download_of_same_link_discards_late_output_and_links_existing() {
    let fx = PipelineFixture::new("concurrent_dup");
    let winner_path = fx.root.join("out").join("winner.mp3");
    let db_for_hook = Arc::clone(&fx.db);
    let path_for_hook = winner_path.clone();
    let driver = Arc::new(CountingToolsDriver {
        on_convert: Some(Box::new(move || {
            std::fs::create_dir_all(path_for_hook.parent().expect("parent")).expect("dir");
            std::fs::write(&path_for_hook, b"winner").expect("write");
            db_for_hook
                .insert_media_item(NewMediaItemRecord {
                    id: "race-winner".into(),
                    title: "Vencedora".into(),
                    author: "Autor".into(),
                    source_url: "https://www.youtube.com/watch?v=raceVid".into(),
                    source_provider: MediaSourceProvider::Youtube,
                    duration_seconds: 180,
                    manual_category: None,
                    audio_format: AudioOutputFormat::Mp3,
                    bitrate_kbps: 320,
                    file_path: path_for_hook.to_string_lossy().into_owned(),
                    cover_art_path: None,
                    created_at_epoch_ms: 1,
                })
                .expect("insert winner");
        })),
        ..CountingToolsDriver::new("https://youtu.be/raceVid?si=abc")
    });
    let job_id = fx
        .run_job(driver, "https://youtu.be/raceVid?si=abc", None)
        .await;

    let job = fx.db.get_download_job(&job_id).expect("job");
    assert_eq!(job.stage, DownloadJobStage::Completed);
    assert_eq!(job.result_media_id.as_deref(), Some("race-winner"));
    assert!(job.status_message.contains("já existia"));
    assert_eq!(fx.ids(), ["race-winner"]);
    assert_eq!(
        std::fs::read_dir(fx.root.join("out")).expect("out").count(),
        1
    );
    assert_eq!(
        std::fs::read_dir(fx.root.join("covers")).map_or(0, |dir| dir.count()),
        0
    );
}
