use serde::{Deserialize, Serialize};

use crate::error::{ArgyError, ArgyResult};

pub const PODCAST_DURATION_THRESHOLD_SECONDS: u64 = 1200;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum MediaCategory {
    Music,
    Podcast,
}

impl MediaCategory {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Music => "music",
            Self::Podcast => "podcast",
        }
    }

    pub fn parse_db_value(raw: &str) -> ArgyResult<Self> {
        match raw {
            "music" => Ok(Self::Music),
            "podcast" => Ok(Self::Podcast),
            other => Err(ArgyError::Database(format!(
                "Categoria inválida no banco: {other}"
            ))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum AudioOutputFormat {
    Mp3,
    M4a,
    Opus,
    Flac,
}

impl AudioOutputFormat {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Mp3 => "mp3",
            Self::M4a => "m4a",
            Self::Opus => "opus",
            Self::Flac => "flac",
        }
    }

    pub fn parse_db_value(raw: &str) -> ArgyResult<Self> {
        match raw {
            "mp3" => Ok(Self::Mp3),
            "m4a" => Ok(Self::M4a),
            "opus" => Ok(Self::Opus),
            "flac" => Ok(Self::Flac),
            other => Err(ArgyError::Database(format!(
                "Formato de áudio inválido no banco: {other}"
            ))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum MediaSourceProvider {
    Youtube,
    GoogleDrive,
}

impl MediaSourceProvider {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Youtube => "youtube",
            Self::GoogleDrive => "google-drive",
        }
    }

    pub fn parse_db_value(raw: &str) -> ArgyResult<Self> {
        match raw {
            "youtube" => Ok(Self::Youtube),
            "google-drive" => Ok(Self::GoogleDrive),
            other => Err(ArgyError::Database(format!(
                "Provedor de origem inválido no banco: {other}"
            ))),
        }
    }
}

pub fn classify_media_category_by_duration(duration_seconds: u64) -> MediaCategory {
    if duration_seconds > PODCAST_DURATION_THRESHOLD_SECONDS {
        return MediaCategory::Podcast;
    }
    MediaCategory::Music
}

pub fn validate_audio_bitrate_kbps(bitrate_kbps: u16) -> ArgyResult<u16> {
    match bitrate_kbps {
        128 | 160 | 192 | 256 | 320 => Ok(bitrate_kbps),
        other => Err(ArgyError::InvalidInput(format!(
            "Bitrate não suportado: {other} kbps. Use 128, 160, 192, 256 ou 320."
        ))),
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MediaItem {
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
    pub file_path: String,
    pub cover_art_path: Option<String>,
    pub last_position_seconds: u64,
    pub created_at_epoch_ms: i64,
    pub playback_start_seconds: u64,
    pub playback_end_seconds: Option<u64>,
}

#[derive(Debug, Clone)]
pub struct NewMediaItemRecord {
    pub id: String,
    pub title: String,
    pub author: String,
    pub source_url: String,
    pub source_provider: MediaSourceProvider,
    pub duration_seconds: u64,
    pub manual_category: Option<MediaCategory>,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
    pub file_path: String,
    pub cover_art_path: Option<String>,
    pub created_at_epoch_ms: i64,
}

#[derive(Debug, Clone, Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MediaLibraryFilter {
    pub category: Option<MediaCategory>,
    pub search_query: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlaylistSummary {
    pub id: String,
    pub name: String,
    pub track_count: u64,
    pub created_at_epoch_ms: i64,
    /// Capas das primeiras faixas, para o mosaico.
    pub preview_covers: Vec<PlaylistCoverTile>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PlaylistCoverTile {
    pub cover_art_path: Option<String>,
    pub category: MediaCategory,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum AccentColor {
    #[default]
    Pink,
    Green,
    Orange,
    Yellow,
    Red,
    Blue,
    Purple,
}

impl AccentColor {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Pink => "pink",
            Self::Green => "green",
            Self::Orange => "orange",
            Self::Yellow => "yellow",
            Self::Red => "red",
            Self::Blue => "blue",
            Self::Purple => "purple",
        }
    }

    pub fn parse_db_value(raw: &str) -> ArgyResult<Self> {
        match raw {
            "pink" => Ok(Self::Pink),
            "green" => Ok(Self::Green),
            "orange" => Ok(Self::Orange),
            "yellow" => Ok(Self::Yellow),
            "red" => Ok(Self::Red),
            "blue" => Ok(Self::Blue),
            "purple" => Ok(Self::Purple),
            other => Err(ArgyError::Database(format!(
                "Cor de destaque inválida no banco: {other}"
            ))),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DesktopAppSettings {
    pub output_directory: String,
    pub default_audio_format: AudioOutputFormat,
    pub default_bitrate_kbps: u16,
    #[serde(default)]
    pub accent_color: AccentColor,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct UpdateAppSettingsInput {
    pub output_directory: String,
    pub default_audio_format: AudioOutputFormat,
    pub default_bitrate_kbps: u16,
    #[serde(default)]
    pub accent_color: AccentColor,
}

#[cfg(test)]
mod tests {
    use super::{
        classify_media_category_by_duration, validate_audio_bitrate_kbps, MediaCategory,
        PODCAST_DURATION_THRESHOLD_SECONDS,
    };

    #[test]
    fn classifies_over_twenty_minutes_strictly_as_podcast() {
        assert_eq!(classify_media_category_by_duration(0), MediaCategory::Music);
        assert_eq!(
            classify_media_category_by_duration(1199),
            MediaCategory::Music
        );
        assert_eq!(
            classify_media_category_by_duration(PODCAST_DURATION_THRESHOLD_SECONDS),
            MediaCategory::Music
        );
        assert_eq!(
            classify_media_category_by_duration(PODCAST_DURATION_THRESHOLD_SECONDS + 1),
            MediaCategory::Podcast
        );
    }

    #[test]
    fn validates_supported_audio_bitrates_only() {
        for bitrate in [128, 160, 192, 256, 320] {
            assert_eq!(validate_audio_bitrate_kbps(bitrate).ok(), Some(bitrate));
        }
        assert!(validate_audio_bitrate_kbps(64).is_err());
        assert!(validate_audio_bitrate_kbps(512).is_err());
    }
}
