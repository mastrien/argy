use std::fs::File;
use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{json, Value};
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipWriter};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};
use crate::package_export::PackageExport;
use crate::package_import::{
    discard_imported_tracks, import_package_track, preview_package, ImportTarget,
    PackageImportOutcome,
};
use crate::package_manifest::parse_package_manifest;
use crate::package_zip::open_package;

struct Fixture {
    root: PathBuf,
    db: LibraryDatabase,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_package_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = LibraryDatabase::open_in_memory(&root.join("out")).expect("db");
        Self { root, db }
    }

    fn add(&self, id: &str, title: &str, audio: &str, cover: bool) {
        let path = self.root.join(format!("{id}.mp3"));
        std::fs::write(&path, audio).expect("audio");
        let cover_path = self.root.join(format!("{id}.jpg"));
        if cover {
            std::fs::write(&cover_path, "jpg").expect("cover");
        }
        self.db
            .insert_media_item(NewMediaItemRecord {
                id: id.into(),
                title: title.into(),
                author: "Banda".into(),
                source_url: format!("https://youtu.be/{id}"),
                source_provider: MediaSourceProvider::Youtube,
                duration_seconds: 180,
                manual_category: None,
                audio_format: AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: path.to_string_lossy().into_owned(),
                cover_art_path: cover.then(|| cover_path.to_string_lossy().into_owned()),
                created_at_epoch_ms: 7,
            })
            .expect("insert");
    }

    fn export(&self, ids: &[&str]) -> (PathBuf, usize) {
        let target = self.root.join("pacote.zip");
        let mut export = PackageExport::begin(target.clone()).expect("begin");
        for id in ids {
            export.add(&self.db, id).expect("add");
        }
        let count = export.finish(99).expect("finish");
        (target, count)
    }

    fn import(&self, package: &Path, track_id: &str) -> ArgyResult<PackageImportOutcome> {
        let target = ImportTarget {
            output_directory: &self.root.join("imported"),
            covers_root: &self.root.join("covers"),
            media_id: &format!("new-{track_id}"),
        };
        import_package_track(&self.db, package, track_id, &target, &content_hash)
    }

    fn files_in(&self, folder: &str) -> usize {
        std::fs::read_dir(self.root.join(folder)).map_or(0, |dir| dir.count())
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

fn manifest(tracks: Value) -> Value {
    json!({"format": "argy-music-package", "formatVersion": 1, "createdAtEpochMs": 1,
        "appVersion": "0.6.0", "tracks": tracks})
}

/// Faixa como o mobile a escreve.
fn track(id: &str, audio_entry: &str) -> Value {
    json!({"id": id, "title": " Faixa\nUm ", "author": "A", "category": "podcast",
        "isCategoryManual": true, "sourceProvider": "google-drive", "sourceUrl": "u",
        "durationSeconds": 60, "audioFormat": "mp3", "bitrateKbps": 128,
        "audioEntry": audio_entry, "coverEntry": null, "createdAtEpochMs": 2})
}

fn write_zip(path: &Path, entries: &[(&str, &[u8])], method: CompressionMethod) {
    let mut writer = ZipWriter::new(File::create(path).expect("zip"));
    for (name, content) in entries {
        let options = SimpleFileOptions::default().compression_method(method);
        writer.start_file(*name, options).expect("entry");
        writer.write_all(content).expect("content");
    }
    writer.finish().expect("finish");
}

fn parse(value: &Value) -> ArgyResult<()> {
    parse_package_manifest(value.to_string().as_bytes()).map(|_| ())
}

#[test]
fn reads_a_manifest_written_by_the_mobile_app() {
    let parsed = parse_package_manifest(
        manifest(json!([track("a", "audio/1.mp3")]))
            .to_string()
            .as_bytes(),
    )
    .expect("manifest");

    assert_eq!(parsed.tracks[0].title, "Faixa Um");
    assert!(parsed.tracks[0].is_category_manual);
}

#[test]
fn rejects_unsafe_names_repetitions_and_other_formats() {
    let bad_entries = [
        "../x.mp3",
        "audio/../x.mp3",
        "audio/a/b.mp3",
        "audio/1.flac",
        "audio/1.exe",
        "C:/x.mp3",
    ];
    for entry in bad_entries {
        assert!(
            parse(&manifest(json!([track("a", entry)]))).is_err(),
            "{entry}"
        );
    }
    let twice = json!([track("a", "audio/1.mp3"), track("b", "audio/1.mp3")]);
    assert!(parse(&manifest(twice)).is_err());
    let same_id = json!([track("a", "audio/1.mp3"), track("a", "audio/2.mp3")]);
    assert!(parse(&manifest(same_id)).is_err());
    let mut newer = manifest(json!([]));
    newer["formatVersion"] = json!(2);
    let message = parse(&newer).expect_err("newer").to_string();
    assert!(message.contains("mais nova"));
    assert!(parse(&json!({"format": "outro"})).is_err());
    for (field, value) in [
        ("bitrateKbps", json!(64)),
        ("durationSeconds", json!(700_000)),
        ("audioHash", json!("abc")),
        ("title", json!("  ")),
        ("title", json!("x".repeat(501))),
        ("coverEntry", json!("covers/1.svg")),
    ] {
        let mut bad = track("a", "audio/1.mp3");
        bad[field] = value;
        assert!(parse(&manifest(json!([bad]))).is_err(), "{field}");
    }
}

#[test]
fn refuses_compressed_missing_or_broken_packages() {
    let fx = Fixture::new("refuse");
    let path = fx.root.join("p.zip");
    let json = manifest(json!([track("a", "audio/1.mp3")])).to_string();
    let entries: [(&str, &[u8]); 2] = [("manifest.json", json.as_bytes()), ("audio/1.mp3", b"abc")];

    write_zip(&path, &entries, CompressionMethod::Stored);
    assert!(open_package(&path).is_ok());
    write_zip(&path, &entries[..1], CompressionMethod::Stored);
    assert!(open_package(&path).is_err(), "áudio ausente");
    write_zip(&path, &entries[1..], CompressionMethod::Stored);
    assert!(open_package(&path).is_err(), "sem manifesto");
    std::fs::write(&path, "não é zip").expect("garbage");
    assert!(open_package(&path).is_err());
}

#[test]
fn exports_a_package_and_imports_it_into_another_library() {
    let source = Fixture::new("round_source");
    source.add("a", "Primeira", "beat-a", true);
    source.add("b", "Segunda", "beat-b", false);
    source.add("gone", "Sumida", "beat-c", false);
    std::fs::remove_file(source.root.join("gone.mp3")).expect("remove");

    let (package, count) = source.export(&["a", "b", "a", "gone"]);

    assert_eq!(count, 2);
    assert!(!source.root.join("pacote.zip.part").exists());
    let other = Fixture::new("round_target");
    let preview = preview_package(&other.db, &package).expect("preview");
    assert_eq!(preview.len(), 2);
    assert_eq!(
        (preview[0].audio_bytes, preview[0].already_in_library),
        (6, false)
    );

    let outcome = other.import(&package, "a").expect("import");

    assert_eq!(
        outcome,
        PackageImportOutcome::Imported {
            media_id: "new-a".into()
        }
    );
    let item = other.db.get_media_item("new-a").expect("item");
    assert_eq!(
        (item.title.as_str(), item.created_at_epoch_ms),
        ("Primeira", 7)
    );
    assert_eq!(
        std::fs::read_to_string(&item.file_path).expect("audio"),
        "beat-a"
    );
    assert!(Path::new(&item.cover_art_path.expect("cover")).exists());
    assert_eq!(other.files_in("imported"), 1);
    assert!(preview_package(&other.db, &package).expect("again")[0].already_in_library);
}

#[test]
fn skips_known_audio_and_leaves_no_temporary_files() {
    let source = Fixture::new("dup_source");
    source.add("a", "Primeira", "same", true);
    let (package, _) = source.export(&["a"]);
    let other = Fixture::new("dup_target");
    other.add("local", "Já tenho", "same", false);

    let outcome = other.import(&package, "a").expect("import");

    assert_eq!(
        outcome,
        PackageImportOutcome::Duplicate {
            existing_title: "Já tenho".into()
        }
    );
    assert_eq!(other.files_in("imported"), 0);
    assert_eq!(other.files_in("covers"), 0);
    assert!(matches!(
        other.import(&package, "missing"),
        Err(ArgyError::NotFound(_))
    ));
}

#[test]
fn a_failed_import_leaves_nothing_and_a_cancelled_one_is_undone() {
    let source = Fixture::new("undo_source");
    source.add("a", "Primeira", "beat", true);
    let (package, _) = source.export(&["a"]);
    let other = Fixture::new("undo_target");
    other
        .db
        .with_connection(|conn| {
            conn.execute_batch(
                "CREATE TRIGGER block BEFORE INSERT ON media_items
                 BEGIN SELECT RAISE(ABORT, 'boom'); END;",
            )?;
            Ok(())
        })
        .expect("trigger");

    assert!(other.import(&package, "a").is_err());
    assert_eq!(other.files_in("imported") + other.files_in("covers"), 0);

    other
        .db
        .with_connection(|conn| {
            conn.execute_batch("DROP TRIGGER block")?;
            Ok(())
        })
        .expect("drop");
    other.import(&package, "a").expect("import");
    discard_imported_tracks(&other.db, &["new-a".to_string()]).expect("undo");

    assert!(other.db.get_media_item("new-a").is_err());
    assert_eq!(other.files_in("imported") + other.files_in("covers"), 0);
}

#[test]
fn an_abandoned_or_empty_export_leaves_no_file() {
    let fx = Fixture::new("abort");
    fx.add("a", "Primeira", "beat", false);
    let target = fx.root.join("p.zip");

    let mut export = PackageExport::begin(target.clone()).expect("begin");
    export.add(&fx.db, "a").expect("add");
    drop(export);
    let empty = PackageExport::begin(target.clone())
        .expect("begin")
        .finish(1);

    assert!(empty.is_err());
    assert!(!target.exists() && !fx.root.join("p.zip.part").exists());
}
