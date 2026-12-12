//! Pacotes hostis: forjados byte a byte quando a biblioteca não os gera.

use std::fs::File;
use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{json, Value};
use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipWriter};

use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};
use crate::package_import::discard_imported_tracks;
use crate::package_manifest::{parse_package_manifest, MAX_PACKAGE_TRACKS};
use crate::package_zip::{open_package, open_package_with_limits, PackageLimits};

const AUDIO: &[u8] = b"audio-bytes";

struct Folder(PathBuf);

impl Folder {
    fn new(name: &str) -> Self {
        let path = std::env::temp_dir().join(format!("argy_hostile_{name}"));
        let _ = std::fs::remove_dir_all(&path);
        std::fs::create_dir_all(&path).expect("folder");
        Self(path)
    }
}

impl Drop for Folder {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn track(id: usize, audio_entry: &str) -> Value {
    json!({"id": format!("t{id}"), "title": "T", "author": "A", "category": "music",
        "isCategoryManual": false, "sourceProvider": "youtube", "sourceUrl": "u",
        "durationSeconds": 1, "audioFormat": "mp3", "bitrateKbps": 128,
        "audioEntry": audio_entry, "coverEntry": null, "createdAtEpochMs": 1})
}

fn manifest(tracks: Vec<Value>) -> String {
    json!({"format": "argy-music-package", "formatVersion": 1, "createdAtEpochMs": 1,
        "appVersion": "1", "tracks": tracks})
    .to_string()
}

fn options() -> SimpleFileOptions {
    SimpleFileOptions::default().compression_method(CompressionMethod::Stored)
}

/// Um pacote válido com os áudios `audio/1.mp3` .. `audio/n.mp3`.
fn package(folder: &Folder, audios: usize) -> PathBuf {
    let path = folder.0.join("p.zip");
    let names: Vec<String> = (1..=audios).map(|n| format!("audio/{n}.mp3")).collect();
    let tracks = names.iter().enumerate().map(|(n, name)| track(n, name));
    let json = manifest(tracks.collect());
    let mut writer = ZipWriter::new(File::create(&path).expect("zip"));
    writer
        .start_file("manifest.json", options())
        .expect("entry");
    writer.write_all(json.as_bytes()).expect("manifest");
    for name in &names {
        writer.start_file(name.as_str(), options()).expect("entry");
        writer.write_all(AUDIO).expect("audio");
    }
    writer.finish().expect("finish");
    path
}

fn positions(bytes: &[u8], needle: &[u8]) -> Vec<usize> {
    bytes
        .windows(needle.len())
        .enumerate()
        .filter(|(_, window)| *window == needle)
        .map(|(index, _)| index)
        .collect()
}

fn patch(path: &Path, change: impl FnOnce(&mut Vec<u8>)) {
    let mut bytes = std::fs::read(path).expect("read");
    change(&mut bytes);
    std::fs::write(path, bytes).expect("write");
}

fn refusal(path: &Path) -> String {
    open_package(path)
        .err()
        .expect("o pacote deveria ser recusado")
        .to_string()
}

#[test]
fn refuses_an_entry_marked_as_compressed() {
    let folder = Folder::new("deflate");
    let path = package(&folder, 1);
    patch(&path, |bytes| {
        // Método de compressão: 8 bytes após "PK\3\4" e 10 após "PK\1\2".
        for (signature, offset) in [(b"PK\x03\x04", 8), (b"PK\x01\x02", 10)] {
            let header = positions(bytes, signature)[1];
            bytes[header + offset] = 8;
        }
    });

    assert!(refusal(&path).contains("comprimidos"));
}

#[test]
fn refuses_repeated_names() {
    let folder = Folder::new("repeated");
    let path = package(&folder, 2);
    patch(&path, |bytes| {
        // Os dois últimos são os cabeçalhos da segunda entrada.
        let found = positions(bytes, b"audio/2.mp3");
        for start in found.iter().rev().take(2) {
            bytes[*start..*start + 11].copy_from_slice(b"audio/1.mp3");
        }
    });

    assert!(refusal(&path).contains("repete"));
}

#[test]
fn refuses_a_symbolic_link() {
    let folder = Folder::new("symlink");
    let path = folder.0.join("p.zip");
    let mut writer = ZipWriter::new(File::create(&path).expect("zip"));
    writer
        .start_file("manifest.json", options())
        .expect("entry");
    let json = manifest(vec![track(0, "audio/1.mp3")]);
    writer.write_all(json.as_bytes()).expect("manifest");
    writer
        .add_symlink("audio/1.mp3", "/etc/passwd", options())
        .expect("symlink");
    writer.finish().expect("finish");

    assert!(refusal(&path).contains("não é um arquivo"));
}

#[test]
fn enforces_the_entry_total_and_manifest_limits() {
    let folder = Folder::new("limits");
    let path = package(&folder, 2);
    let size = AUDIO.len() as u64;
    let open = |entry, total, manifest| {
        let limits = PackageLimits {
            max_entry_bytes: entry,
            max_total_bytes: total,
            max_manifest_bytes: manifest,
        };
        open_package_with_limits(&path, limits).is_ok()
    };

    assert!(open(size, 2 * size, 10_000));
    assert!(!open(size - 1, 2 * size, 10_000), "arquivo");
    assert!(!open(size, 2 * size - 1, 10_000), "total");
    assert!(!open(size, 2 * size, 10), "manifesto");
}

#[test]
fn refuses_too_many_tracks() {
    let tracks = |count: usize| {
        let list = (0..count).map(|n| track(n, &format!("audio/{n}.mp3")));
        parse_package_manifest(manifest(list.collect()).as_bytes()).is_ok()
    };

    assert!(tracks(MAX_PACKAGE_TRACKS));
    assert!(!tracks(MAX_PACKAGE_TRACKS + 1));
}

#[test]
fn a_corrupted_entry_leaves_no_partial_file() {
    let folder = Folder::new("crc");
    let path = package(&folder, 1);
    patch(&path, |bytes| {
        let start = positions(bytes, AUDIO)[0];
        bytes[start] ^= 0xFF;
    });
    let destination = folder.0.join("out.mp3");

    let mut opened = open_package(&path).expect("o índice está íntegro");

    assert!(opened.extract_to("audio/1.mp3", &destination).is_err());
    assert!(!destination.exists());
}

#[test]
fn undoing_an_import_goes_on_past_a_missing_track() {
    let db = LibraryDatabase::open_in_memory(Path::new("out")).expect("db");
    db.insert_media_item(NewMediaItemRecord {
        id: "b".into(),
        title: "B".into(),
        author: "A".into(),
        source_url: "u".into(),
        source_provider: MediaSourceProvider::Youtube,
        duration_seconds: 1,
        manual_category: None,
        audio_format: AudioOutputFormat::Mp3,
        bitrate_kbps: 128,
        file_path: "nao-existe.mp3".into(),
        cover_art_path: None,
        created_at_epoch_ms: 1,
    })
    .expect("insert");

    discard_imported_tracks(&db, &["missing".to_string(), "b".to_string()]).expect("discard");

    assert!(db.get_media_item("b").is_err());
}
