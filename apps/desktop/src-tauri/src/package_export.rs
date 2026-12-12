//! Exportação faixa a faixa, para a interface mostrar progresso e cancelar. O
//! `.zip` só ganha o nome final depois de completo.

use std::fs::File;
use std::io::Write;
use std::path::{Path, PathBuf};

use zip::write::SimpleFileOptions;
use zip::{CompressionMethod, ZipWriter};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::MediaItem;
use crate::package_manifest::{
    clamp_package_text, PackageManifest, PackageTrack, COVER_EXTENSIONS, MAX_ENTRY_BYTES,
    MAX_ID_UNITS, MAX_MANIFEST_BYTES, MAX_PACKAGE_TRACKS, MAX_TEXT_UNITS, MAX_TOTAL_BYTES,
    MAX_URL_UNITS, PACKAGE_FORMAT_NAME, PACKAGE_FORMAT_VERSION, PACKAGE_MANIFEST_ENTRY,
};

pub struct PackageExport {
    writer: Option<ZipWriter<File>>,
    target: PathBuf,
    partial: PathBuf,
    tracks: Vec<PackageTrack>,
    total_bytes: u64,
}

fn options() -> SimpleFileOptions {
    // Áudio e imagem já são comprimidos; o mobile recusa outra forma.
    SimpleFileOptions::default()
        .compression_method(CompressionMethod::Stored)
        .large_file(true)
}

fn zip_error(err: zip::result::ZipError) -> ArgyError {
    ArgyError::Io(format!("Não foi possível gravar o pacote: {err}"))
}

fn file_size(path: &str) -> u64 {
    std::fs::metadata(path).map_or(0, |meta| meta.len())
}

fn exportable_cover(item: &MediaItem) -> Option<(String, String)> {
    let path = item.cover_art_path.as_ref()?;
    let extension = Path::new(path).extension()?.to_str()?.to_ascii_lowercase();
    let is_usable = COVER_EXTENSIONS.contains(&extension.as_str()) && file_size(path) > 0;
    is_usable.then(|| (path.clone(), extension))
}

impl PackageExport {
    pub fn begin(target: PathBuf) -> ArgyResult<Self> {
        let mut partial = target.clone().into_os_string();
        partial.push(".part");
        let partial = PathBuf::from(partial);
        let writer = ZipWriter::new(File::create(&partial)?);
        Ok(Self {
            writer: Some(writer),
            target,
            partial,
            tracks: Vec::new(),
            total_bytes: 0,
        })
    }

    fn writer(&mut self) -> ArgyResult<&mut ZipWriter<File>> {
        self.writer
            .as_mut()
            .ok_or_else(|| ArgyError::Internal("Exportação já encerrada.".to_string()))
    }

    fn add_file(&mut self, entry: &str, source: &str) -> ArgyResult<()> {
        let mut input = File::open(source)?;
        let writer = self.writer()?;
        writer.start_file(entry, options()).map_err(zip_error)?;
        std::io::copy(&mut input, writer)?;
        Ok(())
    }

    /// `false` quando o áudio não está no disco: a faixa fica de fora.
    pub fn add(&mut self, db: &LibraryDatabase, media_id: &str) -> ArgyResult<bool> {
        let item = db.get_media_item(media_id)?;
        let audio_bytes = file_size(&item.file_path);
        if audio_bytes == 0 || self.tracks.iter().any(|track| track.id == item.id) {
            return Ok(false);
        }
        // Um pacote que o app (ou o mobile) recusaria não é gerado.
        let cover_bytes = exportable_cover(&item).map_or(0, |(path, _)| file_size(&path));
        self.total_bytes = self
            .total_bytes
            .saturating_add(audio_bytes)
            .saturating_add(cover_bytes);
        if audio_bytes > MAX_ENTRY_BYTES
            || self.total_bytes > MAX_TOTAL_BYTES
            || self.tracks.len() >= MAX_PACKAGE_TRACKS
        {
            return Err(ArgyError::InvalidInput(
                "O pacote passou do limite de tamanho ou de faixas.".to_string(),
            ));
        }
        let number = self.tracks.len() + 1;
        let audio_entry = format!("audio/{number}.{}", item.audio_format.as_str());
        self.add_file(&audio_entry, &item.file_path)?;
        let cover_entry = match exportable_cover(&item) {
            Some((path, extension)) => {
                let entry = format!("covers/{number}.{extension}");
                self.add_file(&entry, &path)?;
                Some(entry)
            }
            None => None,
        };
        let audio_hash = db.get_audio_hash(media_id)?;
        self.tracks
            .push(package_track(item, audio_entry, cover_entry, audio_hash));
        Ok(true)
    }

    /// Escreve o manifesto e dá o nome final; devolve quantas faixas entraram.
    pub fn finish(mut self, now_ms: i64) -> ArgyResult<usize> {
        if self.tracks.is_empty() {
            return Err(ArgyError::NotFound(
                "Nenhum dos arquivos de áudio escolhidos foi encontrado.".to_string(),
            ));
        }
        let manifest = PackageManifest {
            format: PACKAGE_FORMAT_NAME.to_string(),
            format_version: PACKAGE_FORMAT_VERSION,
            created_at_epoch_ms: now_ms,
            app_version: env!("CARGO_PKG_VERSION").to_string(),
            tracks: std::mem::take(&mut self.tracks),
        };
        let json = serde_json::to_vec(&manifest).map_err(std::io::Error::other)?;
        if json.len() as u64 > MAX_MANIFEST_BYTES {
            return Err(ArgyError::InvalidInput(
                "Há faixas demais para um só pacote.".to_string(),
            ));
        }
        let writer = self.writer()?;
        writer
            .start_file(PACKAGE_MANIFEST_ENTRY, options())
            .map_err(zip_error)?;
        writer.write_all(&json)?;
        if let Some(writer) = self.writer.take() {
            writer.finish().map_err(zip_error)?.sync_all()?;
        }
        std::fs::rename(&self.partial, &self.target)?;
        Ok(manifest.tracks.len())
    }
}

// Cancelar ou falhar não deixa um `.part` para trás.
impl Drop for PackageExport {
    fn drop(&mut self) {
        drop(self.writer.take());
        let _ = std::fs::remove_file(&self.partial);
    }
}

fn package_track(
    item: MediaItem,
    audio_entry: String,
    cover_entry: Option<String>,
    audio_hash: Option<String>,
) -> PackageTrack {
    let title = clamp_package_text(&item.title, MAX_TEXT_UNITS);
    PackageTrack {
        id: clamp_package_text(&item.id, MAX_ID_UNITS),
        title: if title.is_empty() {
            "Sem título".to_string()
        } else {
            title
        },
        author: clamp_package_text(&item.author, MAX_TEXT_UNITS),
        category: item.category,
        is_category_manual: item.is_category_manual,
        source_provider: item.source_provider,
        source_url: clamp_package_text(&item.source_url, MAX_URL_UNITS),
        duration_seconds: item.duration_seconds,
        audio_format: item.audio_format,
        bitrate_kbps: item.bitrate_kbps,
        audio_entry,
        cover_entry,
        audio_hash,
        created_at_epoch_ms: item.created_at_epoch_ms,
    }
}
