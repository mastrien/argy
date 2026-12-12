//! Falhas injetadas: inspeção, banco e exclusão que não obedecem.

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::download_domain::{DownloadJobRecord, DownloadJobStage, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::download_orchestrator_tests::FakeToolsDriver;
use crate::error::{ArgyError, ArgyResult};
use crate::ffmpeg_args_builder::AudioConversionSpec;
use crate::retained_downloads::reopen_retained_job;
use crate::retained_downloads_tests::{video_path, Fixture};
use crate::sidecar_runner::{
    DownloadedTempVideo, MediaToolsDriver, ProbedLocalVideo, YoutubeProbedEntry,
};

#[derive(Default)]
struct FaultyDriver {
    probe_fails: AtomicBool,
    blocks_cleanup: bool,
    lacks_video: AtomicBool,
    download_fails: bool,
}

fn healthy() -> FakeToolsDriver {
    FakeToolsDriver {
        fail_convert: false,
    }
}

impl MediaToolsDriver for FaultyDriver {
    fn probe_youtube_entries(&self, url: &str) -> ArgyResult<Vec<YoutubeProbedEntry>> {
        healthy().probe_youtube_entries(url)
    }

    fn download_youtube_temp_video(
        &self,
        url: &str,
        staging_dir: &Path,
    ) -> ArgyResult<DownloadedTempVideo> {
        if self.download_fails {
            return Err(ArgyError::ToolFailed {
                message: "yt-dlp falhou: ERROR: b".into(),
                diagnostics: vec!["WARNING: a".into(), "ERROR: b".into()],
            });
        }
        healthy().download_youtube_temp_video(url, staging_dir)
    }

    fn probe_local_video(&self, video: &Path) -> ArgyResult<ProbedLocalVideo> {
        if self.probe_fails.load(Ordering::SeqCst) {
            return Err(ArgyError::Internal("ffprobe indisponível".into()));
        }
        let mut probed = healthy().probe_local_video(video)?;
        probed.has_video_stream = !self.lacks_video.load(Ordering::SeqCst);
        Ok(probed)
    }

    fn compute_audio_stream_hash(&self, audio: &Path) -> ArgyResult<String> {
        healthy().compute_audio_stream_hash(audio)
    }

    fn extract_frame_cover(&self, video: &Path, cover: &Path) -> ArgyResult<Option<PathBuf>> {
        healthy().extract_frame_cover(video, cover)
    }

    fn convert_video_to_audio(&self, spec: &AudioConversionSpec) -> ArgyResult<()> {
        healthy().convert_video_to_audio(spec)?;
        if let (true, Some(staging)) = (self.blocks_cleanup, spec.input_video_path.parent()) {
            // Um arquivo no lugar da pasta faz a exclusão falhar em qualquer SO.
            std::fs::remove_dir_all(staging)?;
            std::fs::write(staging, b"x")?;
        }
        Ok(())
    }
}

async fn run(
    fx: &Fixture,
    driver: Arc<FaultyDriver>,
    job: DownloadJobRecord,
    drive: Option<String>,
) {
    process_download_job(
        Arc::clone(&fx.db),
        driver,
        reqwest::Client::new(),
        fx.staging(),
        fx.root.join("covers"),
        job,
        drive,
    )
    .await;
}

async fn serve_one_video() -> String {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    tokio::spawn(async move {
        if let Ok((mut socket, _)) = listener.accept().await {
            let mut request = [0u8; 1024];
            let _ = socket.read(&mut request).await;
            let _ = socket.write_all(b"HTTP/1.1 200 OK\r\nContent-Type: video/mp4\r\nContent-Length: 16\r\nConnection: close\r\n\r\n\x00\x00\x00\x18ftypmp42abcd").await;
        }
    });
    format!("http://{address}")
}

#[tokio::test]
async fn drive_video_survives_a_failed_inspection_and_is_retried() {
    let fx = Fixture::new("drive_probe");
    let driver = Arc::new(FaultyDriver::default());
    driver.probe_fails.store(true, Ordering::SeqCst);
    let request = EnqueueDownloadRequest {
        url: "https://drive.google.com/file/d/video123/view".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    let port: Arc<dyn MediaToolsDriver> = driver.clone();
    let queued = enqueue_download_jobs(&fx.db, &port, &request)
        .await
        .expect("enqueue");
    let id = queued[0].0.id.clone();
    let base = serve_one_video().await;
    run(&fx, Arc::clone(&driver), queued[0].0.clone(), Some(base)).await;

    let failed = fx.job(&id);
    assert_eq!(failed.stage, DownloadJobStage::Failed);
    assert!(!failed.temp_video_deleted && video_path(&failed).exists());

    driver.probe_fails.store(false, Ordering::SeqCst);
    let reopened = reopen_retained_job(&fx.db, &fx.staging(), &id)
        .expect("reopen")
        .expect("queued again");
    run(&fx, driver, reopened, None).await;

    assert_eq!(fx.job(&id).stage, DownloadJobStage::Completed);
    let items = fx.db.list_media_items(Default::default()).expect("items");
    assert_eq!(items[0].duration_seconds, 600);
}

#[tokio::test]
async fn a_drive_file_without_video_is_cancelled_on_download_and_on_retry() {
    for fails_first in [false, true] {
        let fx = Fixture::new(&format!("drive_audio_only_{fails_first}"));
        let driver = Arc::new(FaultyDriver::default());
        driver.lacks_video.store(true, Ordering::SeqCst);
        driver.probe_fails.store(fails_first, Ordering::SeqCst);
        let request = EnqueueDownloadRequest {
            url: "https://drive.google.com/file/d/audio123/view".into(),
            audio_format: None,
            bitrate_kbps: None,
            manual_category: None,
        };
        let port: Arc<dyn MediaToolsDriver> = driver.clone();
        let queued = enqueue_download_jobs(&fx.db, &port, &request)
            .await
            .expect("enqueue");
        let id = queued[0].0.id.clone();
        let base = serve_one_video().await;
        run(&fx, Arc::clone(&driver), queued[0].0.clone(), Some(base)).await;
        if fails_first {
            driver.probe_fails.store(false, Ordering::SeqCst);
            let reopened = reopen_retained_job(&fx.db, &fx.staging(), &id)
                .expect("reopen")
                .expect("queued again");
            run(&fx, driver, reopened, None).await;
        }

        let job = fx.job(&id);
        assert_eq!(job.stage, DownloadJobStage::Cancelled);
        assert!(job.temp_video_deleted && !video_path(&job).exists());
        assert!(!fx.staging().join(&id).exists());
        assert_eq!(fx.media_count(), 0);
    }
}

#[tokio::test]
async fn a_cleanup_failure_is_not_reported_as_deleted() {
    let fx = Fixture::new("cleanup_blocked");
    let job = fx.enqueue().await;
    let driver = Arc::new(FaultyDriver {
        blocks_cleanup: true,
        ..FaultyDriver::default()
    });
    run(&fx, driver, job.clone(), None).await;

    let done = fx.job(&job.id);
    assert_eq!(done.stage, DownloadJobStage::Completed);
    assert!(!done.temp_video_deleted);
    assert!(done.status_message.contains("não pôde ser apagado"));
}

#[tokio::test]
async fn retry_never_leaves_a_job_queued_without_a_runner() {
    let fx = Fixture::new("retry_db_error");
    let failed = fx.failed_job().await;
    fx.db
        .with_connection(|conn| {
            conn.execute_batch(
                "CREATE TRIGGER block_queued BEFORE INSERT ON download_job_events
                 WHEN NEW.stage = 'queued' BEGIN SELECT RAISE(ABORT, 'boom'); END;",
            )?;
            Ok(())
        })
        .expect("trigger");

    assert!(reopen_retained_job(&fx.db, &fx.staging(), &failed.id).is_err());

    assert_eq!(fx.job(&failed.id).stage, DownloadJobStage::Failed);
}

#[tokio::test]
async fn retry_of_an_already_indexed_job_does_not_duplicate_the_media() {
    let fx = Fixture::new("retry_indexed");
    let job = fx.enqueue().await;
    run(&fx, Arc::default(), job.clone(), None).await;
    fx.db
        .with_connection(|conn| {
            conn.execute(
                "UPDATE download_jobs SET stage = 'failed', temp_video_deleted = 0",
                [],
            )?;
            Ok(())
        })
        .expect("simulate");

    let reopened = reopen_retained_job(&fx.db, &fx.staging(), &job.id).expect("reopen");

    assert!(reopened.is_none());
    assert_eq!(fx.job(&job.id).stage, DownloadJobStage::Completed);
    assert_eq!(fx.media_count(), 1);
}

#[tokio::test]
async fn a_failed_indexing_leaves_no_files_and_keeps_the_media_link() {
    let fx = Fixture::new("index_error");
    let job = fx.enqueue().await;
    fx.db
        .with_connection(|conn| {
            conn.execute_batch(
                "CREATE TRIGGER block_media BEFORE INSERT ON media_items
                 BEGIN SELECT RAISE(ABORT, 'boom'); END;",
            )?;
            Ok(())
        })
        .expect("trigger");
    run(&fx, Arc::default(), job.clone(), None).await;

    let failed = fx.job(&job.id);
    assert_eq!(failed.stage, DownloadJobStage::Failed);
    // O vínculo é gravado antes de indexar, para a abertura não duplicar.
    assert!(failed.result_media_id.is_some());
    let audio = std::fs::read_dir(fx.root.join("out")).map_or(0, |dir| dir.count());
    assert_eq!(audio, 0);
}

#[tokio::test]
async fn a_tool_failure_leaves_its_diagnostics_in_the_history() {
    let fx = Fixture::new("diagnostics");
    let job = fx.enqueue().await;
    let driver = Arc::new(FaultyDriver {
        download_fails: true,
        ..FaultyDriver::default()
    });

    run(&fx, driver, job.clone(), None).await;

    let events = fx.db.list_download_job_events(&job.id).expect("events");
    let messages: Vec<&str> = events.iter().map(|ev| ev.message.as_str()).collect();
    assert!(messages.contains(&"Diagnóstico:\nWARNING: a\nERROR: b"));
    assert!(fx
        .job(&job.id)
        .status_message
        .ends_with("yt-dlp falhou: ERROR: b"));
}
