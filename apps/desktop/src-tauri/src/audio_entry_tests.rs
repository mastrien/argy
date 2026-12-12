//! Entradas sem áudio sendo preenchidas por download e importação.

use std::path::PathBuf;
use std::sync::Arc;

use crate::audio_entry::{
    discard_import, find_empty_entry, note_filled_entry, revert_filled_entry,
    save_downloaded_audio, FilledAudio, FilledIds, WantedAudio,
};
use crate::download_domain::EnqueueDownloadRequest;
use crate::download_orchestrator::{enqueue_download_jobs, process_download_job};
use crate::download_orchestrator_tests::FakeToolsDriver;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    AudioOutputFormat, MediaCategory, MediaItem, MediaLibraryFilter, MediaSourceProvider,
    NewMediaItemRecord,
};
use crate::package_export::PackageExport;
use crate::package_import::{
    import_package_track, preview_package, ImportTarget, PackageImportOutcome,
};
use crate::sidecar_runner::MediaToolsDriver;

struct Folder(PathBuf);

impl Folder {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_entry_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        Self(root)
    }

    fn database(&self, name: &str) -> Arc<LibraryDatabase> {
        Arc::new(
            LibraryDatabase::open(&self.0.join(format!("{name}.sqlite3")), &self.0.join(name))
                .expect("db"),
        )
    }
}

impl Drop for Folder {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn add(db: &LibraryDatabase, id: &str, url: &str, duration: u64, file: &str) {
    add_as(db, id, url, duration, file, MediaCategory::Podcast);
}

fn add_as(
    db: &LibraryDatabase,
    id: &str,
    url: &str,
    duration: u64,
    file: &str,
    category: MediaCategory,
) {
    db.insert_media_item(record(id, url, duration, file, category))
        .expect("insert");
}

fn record(
    id: &str,
    url: &str,
    duration: u64,
    file: &str,
    category: MediaCategory,
) -> NewMediaItemRecord {
    NewMediaItemRecord {
        id: id.to_string(),
        title: "Meu nome".to_string(),
        author: "Minha banda".to_string(),
        source_url: url.to_string(),
        source_provider: MediaSourceProvider::Youtube,
        duration_seconds: duration,
        manual_category: Some(category),
        audio_format: AudioOutputFormat::Mp3,
        bitrate_kbps: 320,
        file_path: file.to_string(),
        cover_art_path: None,
        created_at_epoch_ms: 1,
    }
}

fn entry_in_playlist(db: &LibraryDatabase, url: &str, duration: u64) {
    add(db, "cel", url, duration, "");
    db.create_playlist("p", "Viagem", 1).expect("playlist");
    db.add_track_to_playlist("p", "cel").expect("track");
}

fn all(db: &LibraryDatabase) -> Vec<MediaItem> {
    db.list_media_items(MediaLibraryFilter::default())
        .expect("items")
}

/// A entrada virou a faixa: mesmo id, ajustes e playlist, agora com arquivo.
fn assert_filled(db: &LibraryDatabase) -> MediaItem {
    let items = all(db);
    assert_eq!(items.len(), 1, "nenhuma faixa a mais");
    let item = items[0].clone();
    assert_eq!(item.id, "cel");
    assert_eq!(
        (item.title.as_str(), item.author.as_str()),
        ("Meu nome", "Minha banda")
    );
    assert_eq!(item.category, MediaCategory::Podcast);
    assert!(PathBuf::from(&item.file_path).is_file());
    let tracks = db.list_playlist_tracks("p").expect("playlist");
    assert_eq!(tracks.len(), 1);
    item
}

#[test]
fn matches_by_hash_then_by_source_and_never_in_doubt() {
    let folder = Folder::new("find");
    let db = folder.database("db");
    add(&db, "hash", "u1", 100, "");
    add(&db, "fonte", "u2", 100, "");
    add(&db, "com-arquivo", "u3", 100, "C:/x.mp3");
    db.set_audio_hash("hash", "h").expect("hash");
    let find = |hash: Option<&str>, url: &str, duration: u64| {
        let wanted = WantedAudio {
            audio_hash: hash,
            source_provider: MediaSourceProvider::Youtube,
            source_url: url,
            duration_seconds: duration,
        };
        find_empty_entry(&db, &wanted)
            .expect("find")
            .map(|item| item.id)
    };

    assert_eq!(find(Some("h"), "u2", 100), Some("hash".to_string()));
    assert_eq!(find(Some("outro"), "u2", 102), Some("fonte".to_string()));
    assert_eq!(find(None, "u2", 103), None);
    assert_eq!(find(None, "", 100), None);
    assert_eq!(find(None, "u3", 100), None);
    add(&db, "outra-fonte", "u2", 100, "");
    assert_eq!(find(None, "u2", 100), None);
}

#[tokio::test]
async fn downloading_the_same_link_fills_the_entry() {
    let folder = Folder::new("download");
    let db = folder.database("db");
    entry_in_playlist(&db, "https://youtu.be/short", 180);
    let driver: Arc<dyn MediaToolsDriver> = Arc::new(FakeToolsDriver {
        fail_convert: false,
    });
    let request = EnqueueDownloadRequest {
        url: "https://youtu.be/short".into(),
        audio_format: None,
        bitrate_kbps: None,
        manual_category: None,
    };
    let queued = enqueue_download_jobs(&db, &driver, &request)
        .await
        .expect("enqueue");
    let (job, _) = queued
        .into_iter()
        .find(|(job, _)| job.source_url == "https://youtu.be/short")
        .expect("job");

    process_download_job(
        Arc::clone(&db),
        Arc::clone(&driver),
        reqwest::Client::new(),
        folder.0.join("staging"),
        folder.0.join("covers"),
        job.clone(),
        None,
    )
    .await;

    let item = assert_filled(&db);
    // O conversor falso grava o título das tags no arquivo.
    assert_eq!(
        std::fs::read_to_string(&item.file_path).expect("audio"),
        "Meu nome"
    );
    let jobs = db.list_download_jobs().expect("jobs");
    let done = jobs.iter().find(|found| found.id == job.id).expect("done");
    assert_eq!(done.result_media_id.as_deref(), Some("cel"));
}

#[test]
fn importing_a_package_fills_the_entry_and_cancelling_empties_it_again() {
    let folder = Folder::new("import");
    let other = folder.database("other");
    let audio = folder.0.join("origem.mp3");
    std::fs::write(&audio, "som").expect("audio");
    add_as(
        &other,
        "pc",
        "https://youtu.be/a",
        100,
        &audio.to_string_lossy(),
        MediaCategory::Music,
    );
    let package = folder.0.join("pacote.zip");
    let mut export = PackageExport::begin(package.clone()).expect("begin");
    export.add(&other, "pc").expect("add");
    export.finish(1).expect("finish");
    let db = folder.database("db");
    entry_in_playlist(&db, "https://youtu.be/a", 100);

    let preview = preview_package(&db, &package).expect("preview");
    assert!(!preview[0].already_in_library);

    let target = ImportTarget {
        output_directory: &folder.0.join("imported"),
        covers_root: &folder.0.join("covers"),
        media_id: "novo",
    };
    let outcome = import_package_track(&db, &package, "pc", &target, &|path| {
        Ok(std::fs::read_to_string(path)?)
    })
    .expect("import");

    assert_eq!(
        outcome,
        PackageImportOutcome::Imported {
            media_id: "cel".to_string()
        }
    );
    let file = assert_filled(&db).file_path;

    revert_filled_entry(&db, "cel").expect("revert");

    assert!(!PathBuf::from(file).exists());
    assert_eq!(all(&db)[0].file_path, "");
    assert_eq!(db.list_playlist_tracks("p").expect("playlist").len(), 1);
}

#[test]
fn cancelling_empties_filled_entries_and_deletes_only_what_was_created() {
    let folder = Folder::new("cancel");
    let db = folder.database("db");
    let file = |name: &str| {
        let path = folder.0.join(name);
        std::fs::write(&path, "som").expect("audio");
        path
    };
    let filled_file = file("preenchida.mp3");
    let created_file = file("criada.mp3");
    add(&db, "preenchida", "u1", 100, &filled_file.to_string_lossy());
    add(&db, "criada", "u2", 100, &created_file.to_string_lossy());
    let mut filled = FilledIds::new();
    note_filled_entry(&mut filled, "novo-1", "preenchida");
    note_filled_entry(&mut filled, "criada", "criada");
    // Excluída durante a importação: o resto ainda precisa ser desfeito.
    note_filled_entry(&mut filled, "novo-2", "sumiu");
    let ids = ["sumiu", "preenchida", "criada"].map(String::from);

    discard_import(&db, &mut filled, &ids).expect("discard");

    let items = all(&db);
    assert_eq!(items.len(), 1);
    assert_eq!(
        (items[0].id.as_str(), items[0].file_path.as_str()),
        ("preenchida", "")
    );
    assert!(!filled_file.exists() && !created_file.exists());
    assert!(filled.is_empty());
}

#[test]
fn a_track_that_has_audio_is_never_overwritten() {
    let folder = Folder::new("guard");
    let db = folder.database("db");
    add(&db, "a", "u", 100, "C:/original.mp3");
    let new = record("x", "u", 100, "C:/outro.mp3", MediaCategory::Music);
    let audio = FilledAudio::from_record(&new, "h");

    assert!(!db.fill_empty_entry("a", &audio).expect("fill"));

    assert_eq!(all(&db)[0].file_path, "C:/original.mp3");
}

#[test]
fn a_filled_download_keeps_its_file_when_the_job_cannot_be_linked() {
    let folder = Folder::new("unlinked");
    let db = folder.database("db");
    add(&db, "cel", "u", 100, "");
    db.with_connection(|conn| {
        conn.execute_batch("DROP TABLE download_job_events; DROP TABLE download_jobs;")?;
        Ok(())
    })
    .expect("break jobs");
    let new = record("novo", "u", 100, "C:/baixado.mp3", MediaCategory::Music);

    let stored = save_downloaded_audio(&db, "job", new, "h").expect("saved");

    assert_eq!(stored, "cel");
    assert_eq!(all(&db)[0].file_path, "C:/baixado.mp3");
}
