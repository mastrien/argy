//! Manifesto do pacote de músicas, no mesmo formato do mobile. Quem o lê não
//! confia em nada dele: nomes, limites e valores são conferidos aqui.

use std::collections::HashSet;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::{
    validate_audio_bitrate_kbps, AudioOutputFormat, MediaCategory, MediaSourceProvider,
};

pub const PACKAGE_FORMAT_NAME: &str = "argy-music-package";
pub const PACKAGE_FORMAT_VERSION: u32 = 1;
pub const PACKAGE_MANIFEST_ENTRY: &str = "manifest.json";
pub const MAX_PACKAGE_TRACKS: usize = 5000;
pub const MAX_MANIFEST_BYTES: u64 = 8 * 1024 * 1024;
pub const MAX_ENTRY_BYTES: u64 = 1024 * 1024 * 1024;
pub const MAX_TOTAL_BYTES: u64 = 8 * 1024 * 1024 * 1024;
/// Limites de texto em unidades UTF-16, como o mobile conta.
pub const MAX_TEXT_UNITS: usize = 500;
pub const MAX_URL_UNITS: usize = 2000;
pub const MAX_ID_UNITS: usize = 100;
pub const AUDIO_EXTENSIONS: [&str; 4] = ["mp3", "m4a", "opus", "flac"];
pub const COVER_EXTENSIONS: [&str; 4] = ["jpg", "jpeg", "png", "webp"];
const MAX_DURATION_SECONDS: u64 = 7 * 24 * 3600;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PackageTrack {
    pub id: String,
    pub title: String,
    pub author: String,
    pub category: MediaCategory,
    #[serde(default)]
    pub is_category_manual: bool,
    pub source_provider: MediaSourceProvider,
    pub source_url: String,
    pub duration_seconds: u64,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
    pub audio_entry: String,
    pub cover_entry: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub audio_hash: Option<String>,
    pub created_at_epoch_ms: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PackageManifest {
    pub format: String,
    pub format_version: u32,
    pub created_at_epoch_ms: i64,
    pub app_version: String,
    pub tracks: Vec<PackageTrack>,
}

fn invalid(message: impl Into<String>) -> ArgyError {
    ArgyError::InvalidInput(message.into())
}

/// Troca caracteres de controle por espaço e corta no limite.
pub fn clamp_package_text(raw: &str, max_units: usize) -> String {
    let mut units = 0;
    raw.chars()
        .map(|ch| if ch < ' ' { ' ' } else { ch })
        .take_while(|ch| {
            units += ch.len_utf16();
            units <= max_units
        })
        .collect::<String>()
        .trim()
        .to_string()
}

fn checked_text(raw: &str, max_units: usize, name: &str) -> ArgyResult<String> {
    if raw.encode_utf16().count() > max_units {
        return Err(invalid(format!("\"{name}\" é longo demais.")));
    }
    Ok(clamp_package_text(raw, max_units))
}

/// `pasta/nome.ext` com nome simples: o app decide onde grava, nunca o pacote.
fn is_safe_entry(entry: &str, folder: &str, extensions: &[&str]) -> bool {
    let Some((stem, extension)) = entry
        .strip_prefix(folder)
        .and_then(|rest| rest.strip_prefix('/'))
        .and_then(|name| name.split_once('.'))
    else {
        return false;
    };
    (1..=64).contains(&stem.len())
        && stem
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
        && extensions.contains(&extension)
}

fn validate_track(mut track: PackageTrack, position: usize) -> ArgyResult<PackageTrack> {
    let fail = |what: &str| invalid(format!("A faixa {position} {what}."));
    let extension = track.audio_format.as_str();
    if !is_safe_entry(&track.audio_entry, "audio", &AUDIO_EXTENSIONS)
        || !track.audio_entry.ends_with(&format!(".{extension}"))
    {
        return Err(fail("aponta para um arquivo de áudio inválido"));
    }
    if let Some(cover) = &track.cover_entry {
        if !is_safe_entry(cover, "covers", &COVER_EXTENSIONS) {
            return Err(fail("aponta para uma capa inválida"));
        }
    }
    validate_audio_bitrate_kbps(track.bitrate_kbps)?;
    if track.duration_seconds > MAX_DURATION_SECONDS {
        return Err(fail("tem duração inválida"));
    }
    if let Some(hash) = &track.audio_hash {
        if hash.len() != 64 || !hash.chars().all(|ch| ch.is_ascii_hexdigit()) {
            return Err(fail("tem hash de áudio inválido"));
        }
        track.audio_hash = Some(hash.to_ascii_lowercase());
    }
    track.id = checked_text(&track.id, MAX_ID_UNITS, "id")?;
    track.title = checked_text(&track.title, MAX_TEXT_UNITS, "title")?;
    track.author = checked_text(&track.author, MAX_TEXT_UNITS, "author")?;
    track.source_url = checked_text(&track.source_url, MAX_URL_UNITS, "sourceUrl")?;
    if track.title.is_empty() {
        return Err(fail("está sem título"));
    }
    Ok(track)
}

fn require_unique(tracks: &[PackageTrack]) -> ArgyResult<()> {
    let mut ids = HashSet::new();
    let mut entries = HashSet::new();
    for track in tracks {
        let files = std::iter::once(&track.audio_entry).chain(track.cover_entry.as_ref());
        let is_new_id = ids.insert(&track.id);
        let are_new_files = files.into_iter().all(|entry| entries.insert(entry));
        if !is_new_id || !are_new_files {
            return Err(invalid("O pacote repete uma faixa ou um arquivo."));
        }
    }
    Ok(())
}

pub fn parse_package_manifest(json: &[u8]) -> ArgyResult<PackageManifest> {
    let value: Value =
        serde_json::from_slice(json).map_err(|_| invalid("O manifesto não é um JSON válido."))?;
    if value.get("format").and_then(Value::as_str) != Some(PACKAGE_FORMAT_NAME) {
        return Err(invalid("O arquivo não é um pacote de músicas do Argy."));
    }
    let version = value.get("formatVersion").and_then(Value::as_u64);
    if version.is_some_and(|version| version > u64::from(PACKAGE_FORMAT_VERSION)) {
        return Err(invalid(
            "O pacote foi criado por uma versão mais nova do Argy. Atualize o app.",
        ));
    }
    if version != Some(u64::from(PACKAGE_FORMAT_VERSION)) {
        return Err(invalid("Versão do pacote inválida."));
    }
    let mut manifest: PackageManifest = serde_json::from_value(value)
        .map_err(|err| invalid(format!("O manifesto está malformado: {err}")))?;
    if manifest.tracks.len() > MAX_PACKAGE_TRACKS {
        return Err(invalid(format!(
            "O pacote tem faixas demais (o limite é {MAX_PACKAGE_TRACKS})."
        )));
    }
    manifest.tracks = manifest
        .tracks
        .into_iter()
        .enumerate()
        .map(|(index, track)| validate_track(track, index + 1))
        .collect::<ArgyResult<_>>()?;
    require_unique(&manifest.tracks)?;
    Ok(manifest)
}
