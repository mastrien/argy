//! Importação faixa a faixa: a interface chama uma de cada vez, o que dá
//! progresso, cancelamento e desfazer.

use std::path::{Path, PathBuf};

use serde::Serialize;

use crate::audio_dedup::{find_duplicate_media, HashFile};
use crate::audio_entry::{find_empty_entry, FilledAudio, WantedAudio};
use crate::download_orchestrator::sanitize_filename;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{MediaItem, NewMediaItemRecord};
use crate::package_manifest::PackageTrack;
use crate::package_zip::{open_package, OpenPackage};

pub const IMPORT_LEFTOVER_PREFIX: &str = ".argy-import-";

pub fn remove_import_leftovers(directory: &Path) {
    let Ok(entries) = std::fs::read_dir(directory) else {
        return;
    };
    for entry in entries.filter_map(Result::ok) {
        if !entry.file_type().is_ok_and(|kind| kind.is_file()) {
            continue;
        }
        let name = entry.file_name();
        if name.to_string_lossy().starts_with(IMPORT_LEFTOVER_PREFIX) {
            if let Err(err) = std::fs::remove_file(entry.path()) {
                eprintln!("Importação incompleta não removida: {err}");
            }
        }
    }
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PackageTrackPreview {
    pub id: String,
    pub title: String,
    pub author: String,
    pub duration_seconds: u64,
    pub audio_bytes: u64,
    /// Aviso apenas: quem decide pular é o hash, na importação.
    pub already_in_library: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(
    tag = "status",
    rename_all = "camelCase",
    rename_all_fields = "camelCase"
)]
pub enum PackageImportOutcome {
    Imported { media_id: String },
    Duplicate { existing_title: String },
}

/// Pastas e identificador usados por uma faixa importada.
pub struct ImportTarget<'a> {
    pub output_directory: &'a Path,
    pub covers_root: &'a Path,
    pub media_id: &'a str,
}

impl ImportTarget<'_> {
    // Nome montado aqui: nada do pacote vira caminho sem ser saneado.
    fn file_name(&self, track: &PackageTrack) -> String {
        let extension = track.audio_format.as_str();
        format!(
            "{}_{}.{extension}",
            sanitize_filename(&track.title),
            self.media_id
        )
    }
}

fn is_same_track(item: &MediaItem, stored_hash: Option<&str>, track: &PackageTrack) -> bool {
    let same_hash = track.audio_hash.is_some() && track.audio_hash.as_deref() == stored_hash;
    let same_source = !track.source_url.is_empty()
        && item.source_url == track.source_url
        && item.source_provider == track.source_provider;
    let same_labels = item.title.to_lowercase() == track.title.to_lowercase()
        && item.author.to_lowercase() == track.author.to_lowercase()
        && item.duration_seconds.abs_diff(track.duration_seconds) <= 1;
    same_hash || same_source || same_labels
}

pub fn preview_package(db: &LibraryDatabase, path: &Path) -> ArgyResult<Vec<PackageTrackPreview>> {
    let mut package = open_package(path)?;
    let mut existing = Vec::new();
    for item in db.list_media_items(Default::default())? {
        // Sem arquivo aqui, importar é justamente o que falta.
        if item.file_path.is_empty() {
            continue;
        }
        let hash = db.get_audio_hash(&item.id)?;
        existing.push((item, hash));
    }
    let tracks = package.manifest.tracks.clone();
    tracks
        .into_iter()
        .map(|track| {
            let already_in_library = existing
                .iter()
                .any(|(item, hash)| is_same_track(item, hash.as_deref(), &track));
            Ok(PackageTrackPreview {
                audio_bytes: package.size_of(&track.audio_entry)?,
                already_in_library,
                duration_seconds: track.duration_seconds,
                id: track.id,
                title: track.title,
                author: track.author,
            })
        })
        .collect()
}

// Uma capa ruim não impede a música.
fn extract_cover(
    package: &mut OpenPackage,
    track: &PackageTrack,
    target: &ImportTarget<'_>,
) -> Option<PathBuf> {
    let entry = track.cover_entry.as_ref()?;
    let extension = entry.rsplit('.').next()?;
    std::fs::create_dir_all(target.covers_root).ok()?;
    let destination = target
        .covers_root
        .join(format!("{}.{extension}", target.media_id));
    package.extract_to(entry, &destination).ok()?;
    Some(destination)
}

pub fn import_package_track(
    db: &LibraryDatabase,
    path: &Path,
    track_id: &str,
    target: &ImportTarget<'_>,
    hash_file: &HashFile<'_>,
) -> ArgyResult<PackageImportOutcome> {
    let mut package = open_package(path)?;
    let track = package
        .manifest
        .tracks
        .iter()
        .find(|track| track.id == track_id)
        .cloned()
        .ok_or_else(|| ArgyError::NotFound("A faixa não está no pacote.".to_string()))?;
    std::fs::create_dir_all(target.output_directory)?;
    let file_name = target.file_name(&track);
    let audio_path = target.output_directory.join(&file_name);
    // Só ganha o nome final depois de completo.
    let temporary = target
        .output_directory
        .join(format!("{IMPORT_LEFTOVER_PREFIX}{file_name}"));
    package.extract_to(&track.audio_entry, &temporary)?;
    let outcome = store_track(db, &mut package, &track, target, hash_file, &temporary);
    let _ = std::fs::remove_file(&temporary);
    if outcome.is_err() {
        let _ = std::fs::remove_file(&audio_path);
    }
    outcome
}

fn store_track(
    db: &LibraryDatabase,
    package: &mut OpenPackage,
    track: &PackageTrack,
    target: &ImportTarget<'_>,
    hash_file: &HashFile<'_>,
    temporary: &Path,
) -> ArgyResult<PackageImportOutcome> {
    // O hash vem do arquivo extraído; o do manifesto não é confiável.
    let audio_hash = hash_file(temporary)?;
    let existing = find_duplicate_media(
        db,
        &audio_hash,
        track.audio_format,
        track.duration_seconds,
        hash_file,
    )?;
    if let Some(existing) = existing {
        return Ok(PackageImportOutcome::Duplicate {
            existing_title: existing.title,
        });
    }
    let entry = find_empty_entry(
        db,
        &WantedAudio {
            audio_hash: Some(&audio_hash),
            source_provider: track.source_provider,
            source_url: &track.source_url,
            duration_seconds: track.duration_seconds,
        },
    )?;
    let audio_path = target.output_directory.join(target.file_name(track));
    std::fs::rename(temporary, &audio_path)?;
    let cover = extract_cover(package, track, target);
    if let Some(entry) = entry {
        let audio = FilledAudio {
            file_path: audio_path.to_string_lossy().into_owned(),
            cover_art_path: cover.map(|path| path.to_string_lossy().into_owned()),
            audio_format: track.audio_format,
            bitrate_kbps: track.bitrate_kbps,
            duration_seconds: track.duration_seconds,
            audio_hash,
            // A categoria da entrada é do usuário; o pacote não a troca, e
            // assim cancelar não tem o que devolver.
            category: None,
        };
        if !matches!(db.fill_empty_entry(&entry.id, &audio), Ok(true)) {
            if let Some(cover) = &audio.cover_art_path {
                let _ = std::fs::remove_file(cover);
            }
            return Err(ArgyError::InvalidInput(
                "A faixa mudou durante a importação. Tente de novo.".to_string(),
            ));
        }
        return Ok(PackageImportOutcome::Imported { media_id: entry.id });
    }
    let inserted = db.insert_media_item(NewMediaItemRecord {
        id: target.media_id.to_string(),
        title: track.title.clone(),
        author: track.author.clone(),
        source_url: track.source_url.clone(),
        source_provider: track.source_provider,
        duration_seconds: track.duration_seconds,
        manual_category: track.is_category_manual.then_some(track.category),
        audio_format: track.audio_format,
        bitrate_kbps: track.bitrate_kbps,
        file_path: audio_path.to_string_lossy().into_owned(),
        cover_art_path: cover
            .as_ref()
            .map(|path| path.to_string_lossy().into_owned()),
        created_at_epoch_ms: track.created_at_epoch_ms,
    });
    if let Err(err) = inserted {
        if let Some(cover) = cover {
            let _ = std::fs::remove_file(cover);
        }
        return Err(err);
    }
    // Sem o hash a faixa continua válida; a deduplicação o calcula depois.
    if let Err(err) = db.set_audio_hash(target.media_id, &audio_hash) {
        eprintln!("Hash do áudio não gravado: {err}");
    }
    Ok(PackageImportOutcome::Imported {
        media_id: target.media_id.to_string(),
    })
}

/// Desfaz uma importação cancelada: tira da biblioteca e apaga os arquivos.
pub fn discard_imported_tracks(db: &LibraryDatabase, media_ids: &[String]) -> ArgyResult<()> {
    let mut first_error = None;
    for media_id in media_ids {
        // Uma faixa com problema não impede desfazer as outras.
        match discard_track(db, media_id) {
            Ok(()) | Err(ArgyError::NotFound(_)) => {}
            Err(err) => first_error = first_error.or(Some(err)),
        }
    }
    first_error.map_or(Ok(()), Err)
}

fn discard_track(db: &LibraryDatabase, media_id: &str) -> ArgyResult<()> {
    let item = db.get_media_item(media_id)?;
    db.delete_media_item(media_id)?;
    let _ = std::fs::remove_file(&item.file_path);
    if let Some(cover) = &item.cover_art_path {
        let _ = std::fs::remove_file(cover);
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::{remove_import_leftovers, IMPORT_LEFTOVER_PREFIX};

    #[test]
    fn removes_only_import_leftover_files_and_keeps_audio_and_subfolders() {
        let root = std::env::temp_dir().join("argy_import_leftovers_test");
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let leftover_mp3 = root.join(format!("{IMPORT_LEFTOVER_PREFIX}Faixa_m1.mp3"));
        let leftover_flac = root.join(format!("{IMPORT_LEFTOVER_PREFIX}Outra_m2.flac"));
        let kept_audio = root.join("Faixa_m1.mp3");
        let kept_other_dotfile = root.join(".argy-upload-a-1");
        let kept_dir = root.join(format!("{IMPORT_LEFTOVER_PREFIX}pasta"));
        std::fs::write(&leftover_mp3, b"parcial").expect("leftover mp3");
        std::fs::write(&leftover_flac, b"parcial").expect("leftover flac");
        std::fs::write(&kept_audio, b"audio").expect("kept audio");
        std::fs::write(&kept_other_dotfile, b"upload").expect("other dotfile");
        std::fs::create_dir_all(&kept_dir).expect("dir");

        remove_import_leftovers(&root);

        assert!(!leftover_mp3.exists());
        assert!(!leftover_flac.exists());
        assert!(kept_audio.exists());
        assert!(kept_other_dotfile.exists());
        assert!(kept_dir.is_dir());

        remove_import_leftovers(&root.join("nao-existe"));
        let _ = std::fs::remove_dir_all(&root);
    }
}
