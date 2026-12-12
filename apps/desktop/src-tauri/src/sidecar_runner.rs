use std::path::{Path, PathBuf};

use serde::Deserialize;

use std::sync::OnceLock;

use crate::error::{ArgyError, ArgyResult};
use crate::ffmpeg_args_builder::{
    build_ffmpeg_audio_conversion_args, build_ffmpeg_frame_cover_args, build_ffprobe_inspect_args,
    build_yt_dlp_playlist_probe_args, build_yt_dlp_temp_video_download_args, AudioConversionSpec,
};
use crate::ffmpeg_args_builder::{build_ffmpeg_audio_hash_args, parse_audio_hash_output};
use crate::media_metadata::{build_ffmpeg_retag_args, AudioTagRewriteSpec};
use crate::quiet_command::quiet_command;
use crate::yt_dlp_runner::{run_or_discard_managed, run_yt_dlp};
use crate::yt_dlp_update::runs_on_this_machine;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct YoutubeProbedEntry {
    pub url: String,
    pub title: String,
    pub author: String,
    pub duration_seconds: u64,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DownloadedTempVideo {
    pub video_path: PathBuf,
    pub cover_jpg_path: Option<PathBuf>,
    pub bytes: u64,
    pub title: String,
    pub author: String,
    pub duration_seconds: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ProbedLocalVideo {
    pub has_video_stream: bool,
    pub duration_seconds: u64,
}

pub trait MediaToolsDriver: Send + Sync {
    fn probe_youtube_entries(&self, url: &str) -> ArgyResult<Vec<YoutubeProbedEntry>>;
    fn download_youtube_temp_video(
        &self,
        video_url: &str,
        staging_dir: &Path,
    ) -> ArgyResult<DownloadedTempVideo>;
    fn probe_local_video(&self, video_path: &Path) -> ArgyResult<ProbedLocalVideo>;
    fn extract_frame_cover(
        &self,
        video_path: &Path,
        cover_jpg_path: &Path,
    ) -> ArgyResult<Option<PathBuf>>;
    fn convert_video_to_audio(&self, spec: &AudioConversionSpec) -> ArgyResult<()>;
    /// SHA-256 só do stream de áudio, sem tags nem capa.
    fn compute_audio_stream_hash(&self, audio_path: &Path) -> ArgyResult<String>;
}

pub struct SidecarCommandDriver;

/// Cópia do yt-dlp mantida pelo próprio app; tem prioridade sobre a embutida.
pub static MANAGED_YT_DLP: OnceLock<PathBuf> = OnceLock::new();

pub fn resolve_executable(tool_name: &str) -> ArgyResult<PathBuf> {
    let managed = MANAGED_YT_DLP.get().filter(|_| tool_name == "yt-dlp");
    if let Some(path) = managed.filter(|path| path.metadata().is_ok_and(|m| m.len() > 1024)) {
        return Ok(path.clone());
    }
    resolve_bundled_executable(tool_name)
}

fn run_app_yt_dlp(bin: &Path, args: &[String], label: &str) -> ArgyResult<String> {
    run_or_discard_managed(
        bin,
        MANAGED_YT_DLP.get().map(PathBuf::as_path),
        &|binary| run_yt_dlp(binary, args, label),
        &|| resolve_bundled_executable("yt-dlp"),
        &runs_on_this_machine,
    )
}

fn resolve_bundled_executable(tool_name: &str) -> ArgyResult<PathBuf> {
    let exe_suffix = if cfg!(windows) { ".exe" } else { "" };
    if let Ok(current_exe) = std::env::current_exe() {
        if let Some(dir) = current_exe.parent() {
            let sibling = dir.join(format!("{tool_name}{exe_suffix}"));
            if sibling.metadata().is_ok_and(|m| m.len() > 1024) {
                return Ok(sibling);
            }
        }
    }
    let manifest_binaries = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("binaries");
    if let Ok(entries) = std::fs::read_dir(&manifest_binaries) {
        for entry in entries.flatten() {
            let name = entry.file_name().to_string_lossy().to_string();
            if name.starts_with(tool_name) && entry.metadata().is_ok_and(|m| m.len() > 1024) {
                return Ok(entry.path());
            }
        }
    }
    let path_bin = PathBuf::from(format!("{tool_name}{exe_suffix}"));
    if quiet_command(&path_bin).arg("--version").output().is_ok() {
        return Ok(path_bin);
    }
    Err(ArgyError::SidecarUnavailable(format!(
        "Binário real '{tool_name}' não encontrado. Execute `pnpm sidecars:fetch` para provisionar yt-dlp/ffmpeg."
    )))
}

fn run_checked(bin: &Path, args: &[String], label: &str) -> ArgyResult<String> {
    let output = quiet_command(bin).args(args).output().map_err(|err| {
        ArgyError::SidecarUnavailable(format!("Falha ao executar {label}: {err}"))
    })?;
    if !output.status.success() {
        let stderr = String::from_utf8_lossy(&output.stderr);
        return Err(ArgyError::Internal(format!(
            "{label} falhou: {}",
            stderr.trim()
        )));
    }
    Ok(String::from_utf8_lossy(&output.stdout).into_owned())
}

#[derive(Deserialize)]
struct YtDlpJson {
    title: Option<String>,
    uploader: Option<String>,
    channel: Option<String>,
    duration: Option<f64>,
    webpage_url: Option<String>,
    url: Option<String>,
    id: Option<String>,
    entries: Option<Vec<YtDlpJson>>,
}

#[derive(Deserialize)]
struct FfprobeJson {
    format: Option<FfprobeFormat>,
    streams: Option<Vec<FfprobeStream>>,
}
#[derive(Deserialize)]
struct FfprobeFormat {
    duration: Option<String>,
}
#[derive(Deserialize)]
struct FfprobeStream {
    codec_type: Option<String>,
}

impl MediaToolsDriver for SidecarCommandDriver {
    fn probe_youtube_entries(&self, url: &str) -> ArgyResult<Vec<YoutubeProbedEntry>> {
        let ytdlp = resolve_executable("yt-dlp")?;
        let stdout = run_app_yt_dlp(
            &ytdlp,
            &build_yt_dlp_playlist_probe_args(url),
            "yt-dlp probe",
        )?;
        let root: YtDlpJson = serde_json::from_str(&stdout)
            .map_err(|err| ArgyError::Internal(format!("JSON inválido do yt-dlp: {err}")))?;
        if let Some(entries) = root.entries {
            let mut out = Vec::new();
            for entry in entries {
                let entry_url = entry
                    .webpage_url
                    .or(entry.url)
                    .or_else(|| {
                        entry
                            .id
                            .map(|id| format!("https://www.youtube.com/watch?v={id}"))
                    })
                    .unwrap_or_else(|| url.to_string());
                out.push(YoutubeProbedEntry {
                    url: entry_url,
                    title: entry.title.unwrap_or_else(|| "Vídeo YouTube".to_string()),
                    author: entry
                        .uploader
                        .or(entry.channel)
                        .unwrap_or_else(|| "YouTube".to_string()),
                    duration_seconds: entry.duration.map(|d| d.max(0.0) as u64).unwrap_or(0),
                });
            }
            return Ok(out);
        }
        Ok(vec![YoutubeProbedEntry {
            url: root.webpage_url.unwrap_or_else(|| url.to_string()),
            title: root.title.unwrap_or_else(|| "Vídeo YouTube".to_string()),
            author: root
                .uploader
                .or(root.channel)
                .unwrap_or_else(|| "YouTube".to_string()),
            duration_seconds: root.duration.map(|d| d.max(0.0) as u64).unwrap_or(0),
        }])
    }

    fn download_youtube_temp_video(
        &self,
        video_url: &str,
        staging_dir: &Path,
    ) -> ArgyResult<DownloadedTempVideo> {
        let ytdlp = resolve_executable("yt-dlp")?;
        let ffmpeg = resolve_executable("ffmpeg")?;
        let ffprobe = resolve_executable("ffprobe")?;
        std::fs::create_dir_all(staging_dir)?;

        // yt-dlp expects standard ffmpeg/ffprobe filenames inside --ffmpeg-location,
        // whereas dev sidecars include the Rust target triple suffix.
        let tools_dir = staging_dir.join(".tools");
        std::fs::create_dir_all(&tools_dir)?;
        let exe_suffix = if cfg!(windows) { ".exe" } else { "" };
        if ffmpeg.is_file() {
            std::fs::copy(&ffmpeg, tools_dir.join(format!("ffmpeg{exe_suffix}")))?;
        }
        if ffprobe.is_file() {
            std::fs::copy(&ffprobe, tools_dir.join(format!("ffprobe{exe_suffix}")))?;
        }
        let ffmpeg_loc = if tools_dir.join(format!("ffmpeg{exe_suffix}")).exists() {
            Some(tools_dir.as_path())
        } else {
            ffmpeg.parent()
        };

        let template = staging_dir.join("temp_media.%(ext)s");
        run_app_yt_dlp(
            &ytdlp,
            &build_yt_dlp_temp_video_download_args(video_url, &template, ffmpeg_loc),
            "yt-dlp download",
        )?;
        // As cópias do ffmpeg não podem ficar numa pasta que pode ser mantida.
        let _ = std::fs::remove_dir_all(&tools_dir);

        let (video_path, cover_path) = detect_staging_video_and_cover(staging_dir)?;
        let resolved_video = video_path.ok_or_else(|| {
            ArgyError::Internal("Vídeo temporário não gerado pelo yt-dlp.".into())
        })?;
        let bytes = resolved_video.metadata()?.len();
        let probed = self.probe_local_video(&resolved_video)?;
        Ok(DownloadedTempVideo {
            video_path: resolved_video,
            cover_jpg_path: cover_path,
            bytes,
            title: "Vídeo YouTube".to_string(),
            author: "YouTube".to_string(),
            duration_seconds: probed.duration_seconds,
        })
    }

    fn probe_local_video(&self, video_path: &Path) -> ArgyResult<ProbedLocalVideo> {
        let ffprobe = resolve_executable("ffprobe")?;
        let stdout = run_checked(&ffprobe, &build_ffprobe_inspect_args(video_path), "ffprobe")?;
        let parsed: FfprobeJson = serde_json::from_str(&stdout)
            .map_err(|err| ArgyError::Internal(format!("Saída ffprobe inválida: {err}")))?;
        let has_video = parsed
            .streams
            .unwrap_or_default()
            .iter()
            .any(|s| s.codec_type.as_deref() == Some("video"));
        let duration = parsed
            .format
            .and_then(|f| f.duration)
            .and_then(|d| d.parse::<f64>().ok())
            .map(|d| d.max(0.0) as u64)
            .unwrap_or(0);
        Ok(ProbedLocalVideo {
            has_video_stream: has_video,
            duration_seconds: duration,
        })
    }

    fn extract_frame_cover(
        &self,
        video_path: &Path,
        cover_jpg_path: &Path,
    ) -> ArgyResult<Option<PathBuf>> {
        let ffmpeg = resolve_executable("ffmpeg")?;
        let args = build_ffmpeg_frame_cover_args(video_path, cover_jpg_path);
        if run_checked(&ffmpeg, &args, "ffmpeg cover").is_ok() && cover_jpg_path.exists() {
            return Ok(Some(cover_jpg_path.to_path_buf()));
        }
        Ok(None)
    }

    fn compute_audio_stream_hash(&self, audio_path: &Path) -> ArgyResult<String> {
        let ffmpeg = resolve_executable("ffmpeg")?;
        let args = build_ffmpeg_audio_hash_args(audio_path);
        parse_audio_hash_output(&run_checked(&ffmpeg, &args, "ffmpeg hash")?)
    }

    fn convert_video_to_audio(&self, spec: &AudioConversionSpec) -> ArgyResult<()> {
        let ffmpeg = resolve_executable("ffmpeg")?;
        if let Some(parent) = spec.output_audio_path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        run_checked(
            &ffmpeg,
            &build_ffmpeg_audio_conversion_args(spec),
            "ffmpeg convert",
        )?;
        Ok(())
    }
}

pub fn rewrite_audio_tags(spec: &AudioTagRewriteSpec) -> ArgyResult<()> {
    let ffmpeg = resolve_executable("ffmpeg")?;
    run_checked(&ffmpeg, &build_ffmpeg_retag_args(spec), "ffmpeg tags")?;
    Ok(())
}

pub(crate) fn detect_staging_video_and_cover(
    staging_dir: &Path,
) -> ArgyResult<(Option<PathBuf>, Option<PathBuf>)> {
    let mut video_path: Option<PathBuf> = None;
    let mut cover_path: Option<PathBuf> = None;
    for entry in std::fs::read_dir(staging_dir)?.flatten() {
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        let ext = path
            .extension()
            .and_then(|e| e.to_str())
            .map(str::to_ascii_lowercase);
        if matches!(ext.as_deref(), Some("jpg" | "jpeg" | "png" | "webp")) {
            cover_path = Some(path);
        } else {
            video_path = Some(path);
        }
    }
    Ok((video_path, cover_path))
}

#[cfg(test)]
mod tests {
    use super::detect_staging_video_and_cover;

    #[test]
    fn detects_case_insensitive_cover_and_ignores_tools_dir() {
        let temp_root =
            std::env::temp_dir().join(format!("argy-sidecar-cover-test-{}", std::process::id()));
        let tools_dir = temp_root.join(".tools");
        std::fs::create_dir_all(&tools_dir).expect("create tools dir");
        std::fs::write(tools_dir.join("ffmpeg.exe"), b"tool").expect("write tool");
        std::fs::write(temp_root.join("temp_media.WEBM"), b"video").expect("write video");
        std::fs::write(temp_root.join("temp_media.WEBP"), b"cover").expect("write cover");

        let (video, cover) = detect_staging_video_and_cover(&temp_root).expect("scan staging dir");

        assert_eq!(
            video
                .as_deref()
                .and_then(|p| p.file_name())
                .and_then(|n| n.to_str()),
            Some("temp_media.WEBM")
        );
        assert_eq!(
            cover
                .as_deref()
                .and_then(|p| p.file_name())
                .and_then(|n| n.to_str()),
            Some("temp_media.WEBP")
        );

        let _ = std::fs::remove_dir_all(&temp_root);
    }

    #[test]
    fn prefers_the_updated_yt_dlp_only_for_yt_dlp() {
        let folder = std::env::temp_dir().join("argy_managed_priority");
        std::fs::create_dir_all(&folder).expect("folder");
        let managed = folder.join("managed-yt-dlp");
        std::fs::write(&managed, vec![0u8; 4096]).expect("managed");
        let _ = super::MANAGED_YT_DLP.set(managed.clone());

        assert_eq!(
            super::resolve_executable("yt-dlp").expect("yt-dlp"),
            managed
        );
        assert_ne!(
            super::resolve_executable("ffmpeg").ok(),
            Some(managed.clone())
        );
        // A cópia inválida é descartada pelo mesmo caminho do download.
        let _ = super::run_app_yt_dlp(&managed, &["--version".to_string()], "teste");
        assert!(!managed.exists());
        let _ = std::fs::remove_dir_all(folder);
    }
}
