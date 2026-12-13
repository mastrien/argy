//! Mensagens da sincronização (docs/spec-sync.md). O que chega do outro
//! aparelho não é confiável: textos e números são conferidos aqui.

use std::collections::HashSet;

use serde::{Deserialize, Serialize};

use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::{
    validate_audio_bitrate_kbps, AudioOutputFormat, MediaCategory, MediaSourceProvider,
};
use crate::package_manifest::{MAX_ID_UNITS, MAX_PACKAGE_TRACKS, MAX_TEXT_UNITS, MAX_URL_UNITS};

pub const SYNC_PROTOCOL_VERSION: u32 = 1;
const MAX_POSITION_SECONDS: u64 = 7 * 24 * 3600;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncTrack {
    pub id: String,
    pub title: String,
    pub author: String,
    pub source_url: String,
    pub source_provider: MediaSourceProvider,
    pub duration_seconds: u64,
    pub category: MediaCategory,
    pub is_category_manual: bool,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
    pub audio_hash: Option<String>,
    pub playback_start_seconds: u64,
    pub playback_end_seconds: Option<u64>,
    pub last_position_seconds: u64,
    pub last_played_at_epoch_ms: Option<i64>,
    pub created_at_epoch_ms: i64,
    pub has_audio: bool,
    pub has_cover: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncPlaylist {
    pub id: String,
    pub name: String,
    pub created_at_epoch_ms: i64,
    pub track_ids: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncSnapshot {
    pub protocol_version: u32,
    pub tracks: Vec<SyncTrack>,
    pub playlists: Vec<SyncPlaylist>,
}

/// O que o celular manda o PC mudar. Nada daqui apaga um arquivo: só entradas
/// sem áudio podem sair.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct SyncChanges {
    /// Faixas que só o celular tem: viram entradas sem áudio.
    pub new_tracks: Vec<SyncTrack>,
    pub removed_entry_ids: Vec<String>,
    pub tracks: Vec<SyncTrackChange>,
    pub playlists: Vec<SyncPlaylist>,
    pub removed_playlist_ids: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncTrackChange {
    pub id: String,
    pub title: String,
    pub author: String,
    pub category: MediaCategory,
    pub is_category_manual: bool,
    pub playback_start_seconds: u64,
    pub playback_end_seconds: Option<u64>,
    pub last_position_seconds: u64,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncApplyReport {
    pub created_entries: usize,
    pub removed_entries: usize,
    pub updated_tracks: usize,
    pub saved_playlists: usize,
    pub removed_playlists: usize,
    /// Faixas que o PC não tem.
    pub unknown_track_ids: Vec<String>,
}

fn invalid(message: &str) -> ArgyError {
    ArgyError::InvalidInput(message.to_string())
}

fn is_text_within(text: &str, max_units: usize) -> bool {
    text.encode_utf16().count() <= max_units && !text.chars().any(|ch| ch < ' ')
}

/// Um `id` vindo da rede vira nome de arquivo: sem barra e sem começar por
/// ponto. Os do Argy (`media-…`, `pl-…`, `playlist-…`) cabem.
pub(crate) fn is_valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= MAX_ID_UNITS
        && !id.starts_with('.')
        && id
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || "-_.:".contains(ch))
}

fn validate_track_change(change: &SyncTrackChange) -> ArgyResult<()> {
    let is_text_valid = is_valid_id(&change.id)
        && !change.title.trim().is_empty()
        && is_text_within(&change.title, MAX_TEXT_UNITS)
        && is_text_within(&change.author, MAX_TEXT_UNITS);
    if !is_text_valid {
        return Err(invalid("Uma faixa veio com texto inválido."));
    }
    let end = change.playback_end_seconds;
    let is_range_valid = change.playback_start_seconds <= MAX_POSITION_SECONDS
        && change.last_position_seconds <= MAX_POSITION_SECONDS
        && end.is_none_or(|end| end > change.playback_start_seconds && end <= MAX_POSITION_SECONDS);
    if !is_range_valid {
        return Err(invalid("Uma faixa veio com cortes ou posição inválidos."));
    }
    Ok(())
}

fn validate_new_track(track: &SyncTrack) -> ArgyResult<()> {
    validate_track_change(&SyncTrackChange {
        id: track.id.clone(),
        title: track.title.clone(),
        author: track.author.clone(),
        category: track.category,
        is_category_manual: track.is_category_manual,
        playback_start_seconds: track.playback_start_seconds,
        playback_end_seconds: track.playback_end_seconds,
        last_position_seconds: track.last_position_seconds,
    })?;
    validate_audio_bitrate_kbps(track.bitrate_kbps)?;
    let has_valid_hash = track
        .audio_hash
        .as_ref()
        .is_none_or(|hash| hash.len() == 64 && hash.chars().all(|ch| ch.is_ascii_hexdigit()));
    let is_valid = has_valid_hash
        && is_text_within(&track.source_url, MAX_URL_UNITS)
        && track.duration_seconds <= MAX_POSITION_SECONDS
        && track.created_at_epoch_ms >= 0;
    if !is_valid {
        return Err(invalid("Uma faixa nova veio inválida."));
    }
    Ok(())
}

fn validate_playlist(playlist: &SyncPlaylist) -> ArgyResult<()> {
    let is_valid = is_valid_id(&playlist.id)
        && playlist.created_at_epoch_ms >= 0
        && !playlist.name.trim().is_empty()
        && is_text_within(&playlist.name, MAX_TEXT_UNITS)
        && playlist.track_ids.len() <= MAX_PACKAGE_TRACKS
        && playlist.track_ids.iter().all(|id| is_valid_id(id));
    if !is_valid {
        return Err(invalid("Uma playlist veio inválida."));
    }
    let mut seen = HashSet::new();
    if !playlist.track_ids.iter().all(|id| seen.insert(id)) {
        return Err(invalid("Uma playlist repete uma faixa."));
    }
    Ok(())
}

/// Confere o lote inteiro antes de qualquer escrita.
pub fn validate_sync_changes(changes: &SyncChanges) -> ArgyResult<()> {
    let sizes = [
        changes.new_tracks.len(),
        changes.removed_entry_ids.len(),
        changes.tracks.len(),
        changes.playlists.len(),
        changes.removed_playlist_ids.len(),
    ];
    if sizes.iter().any(|size| *size > MAX_PACKAGE_TRACKS) {
        return Err(invalid("Mudanças demais de uma vez."));
    }
    changes.new_tracks.iter().try_for_each(validate_new_track)?;
    if !changes.removed_entry_ids.iter().all(|id| is_valid_id(id)) {
        return Err(invalid("Uma faixa a excluir veio inválida."));
    }
    changes.tracks.iter().try_for_each(validate_track_change)?;
    changes.playlists.iter().try_for_each(validate_playlist)?;
    if !changes
        .removed_playlist_ids
        .iter()
        .all(|id| is_valid_id(id))
    {
        return Err(invalid("Uma playlist a excluir veio inválida."));
    }
    let mut seen: HashSet<&String> = changes.removed_playlist_ids.iter().collect();
    if !changes.playlists.iter().all(|list| seen.insert(&list.id)) {
        return Err(invalid("O envio se contradiz sobre uma playlist."));
    }
    Ok(())
}
