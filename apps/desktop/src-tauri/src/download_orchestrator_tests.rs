use std::path::{Path, PathBuf};
use std::sync::Arc;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::download_domain::{DownloadJobStage, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::error::{ArgyError, ArgyResult};
use crate::ffmpeg_args_builder::AudioConversionSpec;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{MediaCategory, MediaLibraryFilter};
use crate::sidecar_runner::{
    DownloadedTempVideo, MediaToolsDriver, ProbedLocalVideo, YoutubeProbedEntry,
};

pub(crate) struct FakeToolsDriver {
    pub(crate) fail_convert: bool,
}

impl MediaToolsDriver for FakeToolsDriver {
    fn probe_youtube_entries(&self, _url: &str) -> ArgyResult<Vec<YoutubeProbedEntry>> {
        Ok(vec![
            YoutubeProbedEntry {
                url: "https://youtu.be/short".into(),
                title: "Faixa Curta".into(),
                author: "Banda X".into(),
                duration_seconds: 180,
            },
            YoutubeProbedEntry {
                url: "https://youtu.be/long".into(),
                title: "Episódio Longo".into(),
                author: "Pod Y".into(),
                duration_seconds: 1500,
            },
        ])
    }

    fn download_youtube_temp_video(
        &self,
        video_url: &str,
        staging_dir: &Path,
    ) -> ArgyResult<DownloadedTempVideo> {
        std::fs::create_dir_all(staging_dir)?;
        let temp_file = staging_dir.join("temp_video.mp4");
        std::fs::write(&temp_file, b"fake-video-bytes")?;
        let duration = if video_url.contains("long") {
            1500
        } else {
            180
        };
        Ok(DownloadedTempVideo {
            video_path: temp_file,
            cover_jpg_path: None,
            bytes: 16,
            title: "Temp".into(),
            author: "Autor".into(),
            duration_seconds: duration,
        })
    }

    fn probe_local_video(&self, _video_path: &Path) -> ArgyResult<ProbedLocalVideo> {
        Ok(ProbedLocalVideo {
            has_video_stream: true,
            duration_seconds: 600,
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
        if let Some(parent) = spec.output_audio_path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        // Como o ffmpeg real, a falha pode deixar um arquivo parcial.
        std::fs::write(&spec.output_audio_path, spec.title.as_bytes())?;
        if self.fail_convert {
            return Err(ArgyError::Internal("ffmpeg exit 1".into()));
        }
        Ok(())
    }
}

#[tokio::test]
async fn processes_youtube_playlist_cleans_temp_videos_and_persists_covers() {
    let temp_root = std::env::temp_dir().join("argy_orch_yt_test");
    let _ = std::fs::remove_dir_all(&temp_root);
    let out_dir = temp_root.join("out");
    let staging_dir = temp_root.join("staging");
    let covers_dir = temp_root.join("covers");
    let db = Arc::new(LibraryDatabase::open_in_memory(&out_dir).expect("db"));
    let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver {
        fail_convert: false,
    });
    let req = EnqueueDownloadRequest {
        url: "https://www.youtube.com/playlist?list=PL123".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };

    let queued = enqueue_download_jobs(&db, &driver, &req)
        .await
        .expect("enqueue");
    assert_eq!(queued.len(), 2);

    for (job, _) in queued {
        let staging_check = staging_dir.join(&job.id);
        process_download_job(
            Arc::clone(&db),
            Arc::clone(&driver),
            reqwest::Client::new(),
            staging_dir.clone(),
            covers_dir.clone(),
            job,
            None,
        )
        .await;
        assert!(!staging_check.exists());
    }

    let jobs = db.list_download_jobs().expect("list jobs");
    assert!(jobs
        .iter()
        .all(|j| j.stage == DownloadJobStage::Completed && j.temp_video_deleted));
    let events = db.list_download_job_events(&jobs[0].id).expect("events");
    let stages: Vec<DownloadJobStage> = events.iter().map(|ev| ev.stage).collect();
    assert_eq!(
        stages,
        vec![
            DownloadJobStage::Queued,
            DownloadJobStage::ValidatingSource,
            DownloadJobStage::DownloadingTempVideo,
            DownloadJobStage::ConvertingAudio,
            DownloadJobStage::CleaningTempVideo,
            DownloadJobStage::Completed,
        ]
    );

    let items = db
        .list_media_items(MediaLibraryFilter::default())
        .expect("items");
    assert_eq!(items.len(), 2);
    assert!(items.iter().any(|i| i.category == MediaCategory::Music));
    assert!(items.iter().any(|i| i.category == MediaCategory::Podcast));
    for item in &items {
        let cover = item
            .cover_art_path
            .as_deref()
            .expect("persistent cover path");
        assert!(
            Path::new(cover).exists(),
            "cover path {cover} must survive staging cleanup"
        );
    }
    let _ = std::fs::remove_dir_all(&temp_root);
}

#[tokio::test]
async fn cancels_non_video_drive_link_and_keeps_temp_on_conversion_failure() {
    let temp_root = std::env::temp_dir().join("argy_orch_drive_fail");
    let _ = std::fs::remove_dir_all(&temp_root);
    let db = Arc::new(LibraryDatabase::open_in_memory(&temp_root.join("out")).expect("db"));
    let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver { fail_convert: true });

    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let addr = listener.local_addr().expect("addr");
    tokio::spawn(async move {
        if let Ok((mut sock, _)) = listener.accept().await {
            let mut buf = [0u8; 1024];
            let _ = sock.read(&mut buf).await;
            let _ = sock.write_all(b"HTTP/1.1 200 OK\r\nContent-Type: application/pdf\r\nContent-Length: 4\r\nConnection: close\r\n\r\n%PDF").await;
        }
    });

    let drive_req = EnqueueDownloadRequest {
        url: "https://drive.google.com/file/d/pdf123/view".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    let queued = enqueue_download_jobs(&db, &driver, &drive_req)
        .await
        .expect("enqueue drive");
    process_download_job(
        Arc::clone(&db),
        Arc::clone(&driver),
        reqwest::Client::new(),
        temp_root.join("staging"),
        temp_root.join("covers"),
        queued[0].0.clone(),
        Some(format!("http://{addr}")),
    )
    .await;

    let yt_req = EnqueueDownloadRequest {
        url: "https://youtu.be/fail1".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    let yt_queued = enqueue_download_jobs(&db, &driver, &yt_req)
        .await
        .expect("enqueue yt");
    process_download_job(
        Arc::clone(&db),
        Arc::clone(&driver),
        reqwest::Client::new(),
        temp_root.join("staging"),
        temp_root.join("covers"),
        yt_queued[0].0.clone(),
        None,
    )
    .await;

    let jobs = db.list_download_jobs().expect("jobs");
    assert!(jobs
        .iter()
        .any(|j| j.stage == DownloadJobStage::Cancelled && j.cancellation_reason.is_some()));
    assert!(jobs
        .iter()
        .any(|j| j.stage == DownloadJobStage::Failed && !j.temp_video_deleted));
    assert!(db
        .list_media_items(MediaLibraryFilter::default())
        .expect("items")
        .is_empty());
    let _ = std::fs::remove_dir_all(&temp_root);
}
