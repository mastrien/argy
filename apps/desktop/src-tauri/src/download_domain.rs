use serde::{Deserialize, Serialize};
use url::Url;

use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::{AudioOutputFormat, MediaCategory, MediaSourceProvider};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DownloadJobStage {
    Queued,
    ValidatingSource,
    DownloadingTempVideo,
    ConvertingAudio,
    CleaningTempVideo,
    Completed,
    Cancelled,
    Failed,
}

impl DownloadJobStage {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Queued => "queued",
            Self::ValidatingSource => "validating_source",
            Self::DownloadingTempVideo => "downloading_temp_video",
            Self::ConvertingAudio => "converting_audio",
            Self::CleaningTempVideo => "cleaning_temp_video",
            Self::Completed => "completed",
            Self::Cancelled => "cancelled",
            Self::Failed => "failed",
        }
    }

    pub fn parse_db_value(raw: &str) -> ArgyResult<Self> {
        match raw {
            "queued" => Ok(Self::Queued),
            "validating_source" => Ok(Self::ValidatingSource),
            "downloading_temp_video" => Ok(Self::DownloadingTempVideo),
            "converting_audio" => Ok(Self::ConvertingAudio),
            "cleaning_temp_video" => Ok(Self::CleaningTempVideo),
            "completed" => Ok(Self::Completed),
            "cancelled" => Ok(Self::Cancelled),
            "failed" => Ok(Self::Failed),
            other => Err(ArgyError::Database(format!(
                "Estágio de download inválido no banco: {other}"
            ))),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DownloadJobRecord {
    pub id: String,
    pub source_url: String,
    pub source_provider: MediaSourceProvider,
    pub title: String,
    pub author: String,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
    pub manual_category: Option<MediaCategory>,
    pub stage: DownloadJobStage,
    pub progress_percent: u8,
    pub temp_video_path: Option<String>,
    pub temp_video_bytes: Option<u64>,
    pub temp_video_deleted: bool,
    pub status_message: String,
    pub cancellation_reason: Option<String>,
    pub result_media_id: Option<String>,
    pub created_at_epoch_ms: i64,
    pub updated_at_epoch_ms: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DownloadJobAuditEvent {
    pub id: i64,
    pub job_id: String,
    pub stage: DownloadJobStage,
    pub message: String,
    pub created_at_epoch_ms: i64,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EnqueueDownloadRequest {
    pub url: String,
    pub audio_format: Option<AudioOutputFormat>,
    pub bitrate_kbps: Option<u16>,
    pub manual_category: Option<MediaCategory>,
}

pub fn detect_download_source_provider(raw_url: &str) -> ArgyResult<MediaSourceProvider> {
    let parsed = Url::parse(raw_url.trim())
        .map_err(|_| ArgyError::InvalidInput("URL informada é inválida.".to_string()))?;
    if parsed.scheme() != "http" && parsed.scheme() != "https" {
        return Err(ArgyError::InvalidInput(
            "Apenas URLs HTTP/HTTPS são suportadas.".to_string(),
        ));
    }
    let host = parsed.host_str().unwrap_or_default().to_ascii_lowercase();
    if host == "youtu.be" || host == "youtube.com" || host.ends_with(".youtube.com") {
        return Ok(MediaSourceProvider::Youtube);
    }
    if host == "drive.google.com" || host == "docs.google.com" {
        return Ok(MediaSourceProvider::GoogleDrive);
    }
    Err(ArgyError::InvalidInput(
        "Origem não suportada. Use links do YouTube ou Google Drive.".to_string(),
    ))
}

fn validate_drive_file_id(raw_id: &str) -> ArgyResult<String> {
    let trimmed = raw_id.trim();
    if trimmed.is_empty()
        || !trimmed
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
    {
        return Err(ArgyError::InvalidInput(
            "ID do arquivo do Google Drive inválido.".to_string(),
        ));
    }
    Ok(trimmed.to_string())
}

pub fn extract_google_drive_file_id(raw_url: &str) -> ArgyResult<String> {
    let parsed = Url::parse(raw_url.trim())
        .map_err(|_| ArgyError::InvalidInput("Link do Google Drive inválido.".to_string()))?;
    if parsed.scheme() != "http" && parsed.scheme() != "https" {
        return Err(ArgyError::InvalidInput(
            "Apenas URLs HTTP/HTTPS são suportadas.".to_string(),
        ));
    }
    let host = parsed.host_str().unwrap_or_default().to_ascii_lowercase();
    if host != "drive.google.com" && host != "docs.google.com" {
        return Err(ArgyError::InvalidInput(
            "O link informado não pertence ao Google Drive.".to_string(),
        ));
    }

    let segments: Vec<&str> = parsed
        .path_segments()
        .map(|s| s.collect())
        .unwrap_or_default();
    if let Some(pos) = segments.iter().position(|seg| *seg == "d") {
        if let Some(file_id) = segments.get(pos + 1).filter(|id| !id.trim().is_empty()) {
            return validate_drive_file_id(file_id);
        }
    }

    if let Some((_, value)) = parsed
        .query_pairs()
        .find(|(key, val)| key == "id" && !val.trim().is_empty())
    {
        return validate_drive_file_id(&value);
    }

    Err(ArgyError::InvalidInput(
        "Não foi possível extrair o ID do arquivo no link do Google Drive.".to_string(),
    ))
}

fn is_valid_source_id(raw_id: &str) -> bool {
    !raw_id.is_empty()
        && raw_id.len() <= 64
        && raw_id
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '_' || ch == '-')
}

pub fn extract_youtube_video_id(raw_url: &str) -> Option<String> {
    let parsed = Url::parse(raw_url.trim()).ok()?;
    if parsed.scheme() != "http" && parsed.scheme() != "https" {
        return None;
    }
    let host = parsed.host_str()?.to_ascii_lowercase();
    let segments: Vec<&str> = parsed
        .path_segments()
        .map(|parts| parts.filter(|seg| !seg.is_empty()).collect())
        .unwrap_or_default();

    let candidate = if host == "youtu.be" {
        segments.first().map(|seg| (*seg).to_string())
    } else if host == "youtube.com" || host.ends_with(".youtube.com") {
        parsed
            .query_pairs()
            .find(|(key, val)| key == "v" && !val.trim().is_empty())
            .map(|(_, val)| val.trim().to_string())
            .or_else(|| match segments.as_slice() {
                ["shorts" | "embed" | "live" | "v", id, ..] => Some((*id).to_string()),
                _ => None,
            })
    } else {
        None
    }?;
    let trimmed = candidate.trim();
    is_valid_source_id(trimmed).then(|| trimmed.to_string())
}

/// Chave canônica por provedor e identificador do vídeo/arquivo, ignorando
/// parâmetros de playlist, tempo ou formato do link.
pub fn canonical_media_source_key(provider: MediaSourceProvider, raw_url: &str) -> Option<String> {
    match provider {
        MediaSourceProvider::Youtube => {
            extract_youtube_video_id(raw_url).map(|id| format!("youtube:{id}"))
        }
        MediaSourceProvider::GoogleDrive => extract_google_drive_file_id(raw_url)
            .ok()
            .map(|id| format!("google_drive:{id}")),
    }
}

pub fn has_same_canonical_source(
    provider_a: MediaSourceProvider,
    url_a: &str,
    provider_b: MediaSourceProvider,
    url_b: &str,
) -> bool {
    if provider_a != provider_b {
        return false;
    }
    match (
        canonical_media_source_key(provider_a, url_a),
        canonical_media_source_key(provider_b, url_b),
    ) {
        (Some(key_a), Some(key_b)) => key_a == key_b,
        _ => !url_a.trim().is_empty() && url_a.trim() == url_b.trim(),
    }
}

pub fn is_video_mime_type(content_type: &str) -> bool {
    let mime = content_type
        .split(';')
        .next()
        .unwrap_or_default()
        .trim()
        .to_ascii_lowercase();
    mime.starts_with("video/")
}

pub fn has_video_container_signature(header: &[u8]) -> bool {
    if header.len() >= 8 && &header[4..8] == b"ftyp" {
        return true;
    }
    if header.starts_with(&[0x1A, 0x45, 0xDF, 0xA3]) {
        return true;
    }
    if header.len() >= 12 && &header[0..4] == b"RIFF" && &header[8..12] == b"AVI " {
        return true;
    }
    header.starts_with(b"FLV\x01")
}

#[cfg(test)]
mod tests {
    use super::{
        canonical_media_source_key, detect_download_source_provider, extract_google_drive_file_id,
        extract_youtube_video_id, has_same_canonical_source, has_video_container_signature,
        is_video_mime_type,
    };
    use crate::media_domain::MediaSourceProvider;

    #[test]
    fn canonicalizes_youtube_and_google_drive_link_variants() {
        let youtube_variants = [
            "https://youtu.be/dQw4w9WgXcQ?si=token123",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&index=4&t=42s",
            "https://music.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://m.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.youtube.com/shorts/dQw4w9WgXcQ?feature=share",
            "https://www.youtube.com/embed/dQw4w9WgXcQ",
            "https://www.youtube.com/live/dQw4w9WgXcQ",
            "https://www.youtube.com/v/dQw4w9WgXcQ",
        ];
        for url in youtube_variants {
            assert_eq!(
                canonical_media_source_key(MediaSourceProvider::Youtube, url).as_deref(),
                Some("youtube:dQw4w9WgXcQ"),
                "{url}"
            );
        }
        assert_eq!(
            extract_youtube_video_id("https://www.youtube.com/playlist?list=PL123"),
            None
        );
        assert_eq!(
            canonical_media_source_key(
                MediaSourceProvider::Youtube,
                "https://drive.google.com/file/d/abc/view"
            ),
            None
        );

        let drive_variants = [
            "https://drive.google.com/file/d/abc_123-XYZ/view?usp=sharing",
            "https://drive.google.com/open?id=abc_123-XYZ",
            "https://drive.google.com/uc?id=abc_123-XYZ&export=download",
        ];
        for url in drive_variants {
            assert_eq!(
                canonical_media_source_key(MediaSourceProvider::GoogleDrive, url).as_deref(),
                Some("google_drive:abc_123-XYZ"),
                "{url}"
            );
        }
        assert_eq!(
            canonical_media_source_key(
                MediaSourceProvider::GoogleDrive,
                "ftp://drive.google.com/open?id=abc_123-XYZ"
            ),
            None
        );
        assert!(has_same_canonical_source(
            MediaSourceProvider::Youtube,
            "https://youtu.be/abc?si=1",
            MediaSourceProvider::Youtube,
            "https://www.youtube.com/watch?v=abc&list=PL9",
        ));
        assert!(!has_same_canonical_source(
            MediaSourceProvider::Youtube,
            "https://youtu.be/abc",
            MediaSourceProvider::Youtube,
            "https://youtu.be/xyz",
        ));
    }

    #[test]
    fn extracts_drive_ids_from_share_and_uc_urls() {
        assert_eq!(
            extract_google_drive_file_id("https://drive.google.com/file/d/abc_123-XYZ/view")
                .expect("extract /d/ id"),
            "abc_123-XYZ"
        );
        assert_eq!(
            extract_google_drive_file_id("https://drive.google.com/open?id=file999")
                .expect("extract query id"),
            "file999"
        );
        assert!(extract_google_drive_file_id("https://drive.google.com/drive/my-drive").is_err());
        assert!(
            extract_google_drive_file_id("https://drive.google.com/open?id=a%2F..%2Fx").is_err()
        );
        assert!(extract_google_drive_file_id("https://youtube.com/watch?v=1").is_err());
    }

    #[test]
    fn validates_video_mime_and_magic_signatures() {
        assert!(is_video_mime_type("video/mp4; charset=binary"));
        assert!(!is_video_mime_type("application/pdf"));
        assert!(has_video_container_signature(b"\x00\x00\x00\x18ftypmp42"));
        assert!(has_video_container_signature(&[
            0x1A, 0x45, 0xDF, 0xA3, 0x9F
        ]));
        assert!(!has_video_container_signature(b"%PDF-1.7"));
        assert_eq!(
            detect_download_source_provider("https://youtu.be/demo").ok(),
            Some(MediaSourceProvider::Youtube)
        );
    }
}
