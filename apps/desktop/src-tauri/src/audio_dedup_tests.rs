use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::audio_dedup::{find_duplicate_media, remove_duplicate_media, resolve_media_hash};
use crate::download_domain::{DownloadJobStage, EnqueueDownloadRequest};
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::download_orchestrator_tests::FakeToolsDriver;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};
use crate::sidecar_runner::MediaToolsDriver;

struct Fixture {
    root: PathBuf,
    db: Arc<LibraryDatabase>,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_dedup_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = Arc::new(LibraryDatabase::open_in_memory(&root.join("out")).expect("db"));
        Self { root, db }
    }

    fn add(&self, id: &str, audio: &str) -> PathBuf {
        let path = self.root.join(format!("{id}.mp3"));
        std::fs::write(&path, audio).expect("audio");
        let cover = self.root.join(format!("{id}.jpg"));
        std::fs::write(&cover, "jpg").expect("cover");
        self.db
            .insert_media_item(NewMediaItemRecord {
                id: id.into(),
                title: id.to_uppercase(),
                author: "A".into(),
                source_url: "https://youtu.be/x".into(),
                source_provider: MediaSourceProvider::Youtube,
                duration_seconds: 180,
                manual_category: None,
                audio_format: AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: path.to_string_lossy().into_owned(),
                cover_art_path: Some(cover.to_string_lossy().into_owned()),
                created_at_epoch_ms: 1,
            })
            .expect("insert");
        path
    }

    fn hash(&self, id: &str) {
        resolve_media_hash(&self.db, id, &content_hash).expect("hash");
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
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn content_hash(path: &Path) -> ArgyResult<String> {
    Ok(std::fs::read_to_string(path)?)
}

#[test]
fn stores_the_hash_once_and_skips_missing_files() {
    let fx = Fixture::new("resolve");
    let path = fx.add("a", "same");

    let first = resolve_media_hash(&fx.db, "a", &content_hash)
        .expect("resolve")
        .expect("hashed");
    assert_eq!((first.audio_hash.as_str(), first.size_bytes), ("same", 4));
    let cached = resolve_media_hash(&fx.db, "a", &|_| {
        Err(ArgyError::Internal("não deveria ler".into()))
    })
    .expect("cached");
    assert_eq!(cached, Some(first));

    std::fs::remove_file(path).expect("remove");
    let missing = resolve_media_hash(&fx.db, "a", &content_hash).expect("missing");
    assert_eq!(missing, None);
}

#[test]
fn finds_a_duplicate_among_indexed_and_legacy_tracks() {
    let fx = Fixture::new("find");
    fx.add("legacy", "beat");
    let find = |hash: &str, format, duration| {
        find_duplicate_media(&fx.db, hash, format, duration, &content_hash)
            .expect("find")
            .map(|item| item.id)
    };

    assert_eq!(find("beat", AudioOutputFormat::Flac, 180), None);
    assert_eq!(find("beat", AudioOutputFormat::Mp3, 190), None);
    assert_eq!(find("other", AudioOutputFormat::Mp3, 181), None);
    assert_eq!(
        find("beat", AudioOutputFormat::Mp3, 181).as_deref(),
        Some("legacy")
    );
    // Já indexada: vale mesmo com outro formato.
    assert_eq!(
        find("beat", AudioOutputFormat::Flac, 10).as_deref(),
        Some("legacy")
    );
}

#[test]
fn removes_a_copy_and_moves_its_playlist_places_to_the_kept_one() {
    let fx = Fixture::new("remove");
    let kept = fx.add("keep", "beat");
    let copy = fx.add("copy", "beat");
    fx.hash("keep");
    fx.hash("copy");
    for (playlist, tracks) in [("only-copy", vec!["copy"]), ("both", vec!["keep", "copy"])] {
        fx.db
            .create_playlist(playlist, playlist, 1)
            .expect("playlist");
        for track in tracks {
            fx.db.add_track_to_playlist(playlist, track).expect("track");
        }
    }

    let freed = remove_duplicate_media(&fx.db, "keep", "copy", &content_hash).expect("remove");

    assert_eq!(freed, 4);
    assert_eq!(fx.ids(), ["keep"]);
    assert!(kept.exists() && !copy.exists());
    assert!(fx.root.join("keep.jpg").exists() && !fx.root.join("copy.jpg").exists());
    for playlist in ["only-copy", "both"] {
        let tracks = fx.db.list_playlist_tracks(playlist).expect("tracks");
        assert_eq!(tracks.len(), 1, "{playlist}");
        assert_eq!(tracks[0].id, "keep");
    }
}

#[test]
fn refuses_to_delete_when_the_tracks_differ_or_the_kept_file_is_gone() {
    let fx = Fixture::new("refuse");
    let kept = fx.add("keep", "beat");
    let copy = fx.add("copy", "beat");
    fx.add("other", "noise");
    fx.hash("keep");
    fx.hash("copy");

    fx.hash("other");
    assert!(
        remove_duplicate_media(&fx.db, "keep", "other", &content_hash).is_err(),
        "áudio diferente"
    );
    assert!(
        remove_duplicate_media(&fx.db, "keep", "keep", &content_hash).is_err(),
        "a própria"
    );
    std::fs::remove_file(kept).expect("remove kept");
    assert!(
        remove_duplicate_media(&fx.db, "keep", "copy", &content_hash).is_err(),
        "mantida sumiu"
    );

    assert!(copy.exists());
    assert_eq!(fx.ids().len(), 3);
}

#[test]
fn rereads_the_files_before_deleting_anything() {
    let fx = Fixture::new("stale");
    let kept = fx.add("keep", "beat");
    let copy = fx.add("copy", "beat");
    fx.hash("keep");
    fx.hash("copy");
    // Outro programa alterou o arquivo que seria mantido.
    std::fs::write(&kept, "cut!").expect("overwrite");

    let result = remove_duplicate_media(&fx.db, "keep", "copy", &content_hash);

    assert!(result.is_err());
    assert!(copy.exists(), "a única cópia íntegra fica");
    assert_eq!(
        fx.db.get_audio_hash("keep").expect("hash").as_deref(),
        Some("cut!")
    );
    let found = find_duplicate_media(&fx.db, "beat", AudioOutputFormat::Mp3, 180, &content_hash)
        .expect("find")
        .map(|item| item.id);
    assert_eq!(
        found.as_deref(),
        Some("copy"),
        "a alterada não vale como existente"
    );
}

#[test]
fn keeps_a_cover_the_kept_copy_did_not_have_and_a_shared_one() {
    let fx = Fixture::new("covers");
    fx.add("keep", "beat");
    fx.add("copy", "beat");
    fx.db
        .with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET cover_art_path = NULL WHERE id = 'keep'",
                [],
            )?;
            Ok(())
        })
        .expect("no cover");

    remove_duplicate_media(&fx.db, "keep", "copy", &content_hash).expect("remove");

    let cover = fx.db.get_media_item("keep").expect("kept").cover_art_path;
    assert!(cover.is_some_and(|path| Path::new(&path).exists()));
}

#[test]
fn a_stale_cached_hash_does_not_count_as_an_existing_track() {
    let fx = Fixture::new("stale_find");
    let path = fx.add("keep", "beat");
    fx.hash("keep");
    std::fs::write(path, "cut!").expect("overwrite");

    let found = find_duplicate_media(&fx.db, "beat", AudioOutputFormat::Mp3, 180, &content_hash)
        .expect("find");

    assert!(found.is_none());
}

#[test]
fn removal_is_refused_if_the_kept_track_vanishes_while_reading() {
    let fx = Fixture::new("vanishes");
    fx.add("keep", "beat");
    let copy = fx.add("copy", "beat");
    // Outra remoção apaga a mantida entre a leitura e a transação.
    let remove_kept_while_reading = |path: &Path| {
        if path.ends_with("copy.mp3") {
            fx.db.delete_media_item("keep")?;
        }
        content_hash(path)
    };

    let result = remove_duplicate_media(&fx.db, "keep", "copy", &remove_kept_while_reading);

    assert!(result.is_err());
    assert!(copy.exists());
    assert_eq!(fx.ids(), ["copy"]);
}

#[tokio::test]
async fn a_download_that_cannot_be_hashed_leaves_no_files() {
    let fx = Fixture::new("hash_fails");
    let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver {
        fail_convert: false,
    });
    let request = EnqueueDownloadRequest {
        url: "https://youtu.be/one".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    // Uma faixa antiga sem hash cuja leitura quebra o banco no meio.
    fx.db
        .with_connection(|conn| {
            conn.execute_batch(
                "CREATE TRIGGER block_hash BEFORE UPDATE OF audio_hash ON media_items
                 BEGIN SELECT RAISE(ABORT, 'boom'); END;",
            )?;
            Ok(())
        })
        .expect("trigger");
    fx.add("legacy", "Temp");
    let queued = enqueue_download_jobs(&fx.db, &driver, &request)
        .await
        .expect("enqueue");
    let id = queued[0].0.id.clone();
    process_download_job(
        Arc::clone(&fx.db),
        driver,
        reqwest::Client::new(),
        fx.root.join("staging"),
        fx.root.join("covers"),
        queued[0].0.clone(),
        None,
    )
    .await;

    let job = fx.db.get_download_job(&id).expect("job");
    assert_eq!(fx.ids(), ["legacy"]);
    for folder in ["out", "covers"] {
        let files = std::fs::read_dir(fx.root.join(folder)).map_or(0, |dir| dir.count());
        assert_eq!(
            files,
            usize::from(job.stage == DownloadJobStage::Completed),
            "{folder}"
        );
    }
}

#[tokio::test]
async fn a_download_of_known_audio_points_to_the_existing_track() {
    let fx = Fixture::new("pipeline");
    let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver {
        fail_convert: false,
    });
    let request = EnqueueDownloadRequest {
        url: "https://youtu.be/one".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    let mut ids = Vec::new();
    for _ in 0..2 {
        let queued = enqueue_download_jobs(&fx.db, &driver, &request)
            .await
            .expect("enqueue");
        let job = queued[0].0.clone();
        ids.push(job.id.clone());
        process_download_job(
            Arc::clone(&fx.db),
            Arc::clone(&driver),
            reqwest::Client::new(),
            fx.root.join("staging"),
            fx.root.join("covers"),
            job,
            None,
        )
        .await;
    }

    let first = fx.db.get_download_job(&ids[0]).expect("first");
    let second = fx.db.get_download_job(&ids[1]).expect("second");
    assert_eq!(second.stage, DownloadJobStage::Completed);
    assert_eq!(second.result_media_id, first.result_media_id);
    assert!(second.status_message.contains("já existia"));
    let kept = first.result_media_id.as_deref().expect("media");
    assert!(
        fx.db.get_audio_hash(kept).expect("hash").is_some(),
        "hash gravado no download"
    );
    assert_eq!(fx.ids().len(), 1);
    for folder in ["out", "covers"] {
        let files = std::fs::read_dir(fx.root.join(folder)).map_or(0, |dir| dir.count());
        assert_eq!(files, 1, "{folder}");
    }
}
