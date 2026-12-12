use std::path::PathBuf;

use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::AudioOutputFormat;

#[derive(Debug, Clone)]
pub struct AudioConversionSpec {
    pub input_video_path: PathBuf,
    pub output_audio_path: PathBuf,
    pub cover_jpg_path: Option<PathBuf>,
    pub title: String,
    pub author: String,
    pub audio_format: AudioOutputFormat,
    pub bitrate_kbps: u16,
}

pub fn build_yt_dlp_playlist_probe_args(url: &str) -> Vec<String> {
    vec![
        "--dump-single-json".to_string(),
        "--flat-playlist".to_string(),
        url.to_string(),
    ]
}

pub fn build_yt_dlp_temp_video_download_args(
    url: &str,
    output_template: &std::path::Path,
    ffmpeg_location: Option<&std::path::Path>,
) -> Vec<String> {
    let mut args = vec![
        "--no-playlist".to_string(),
        "-f".to_string(),
        "bv*+ba/b".to_string(),
        "--write-thumbnail".to_string(),
        "--convert-thumbnails".to_string(),
        "jpg".to_string(),
    ];
    if let Some(ffmpeg_dir) = ffmpeg_location {
        args.push("--ffmpeg-location".to_string());
        args.push(ffmpeg_dir.to_string_lossy().into_owned());
    }
    args.extend([
        "-o".to_string(),
        output_template.to_string_lossy().into_owned(),
        url.to_string(),
    ]);
    args
}

pub fn build_ffprobe_inspect_args(video_path: &std::path::Path) -> Vec<String> {
    vec![
        "-v".to_string(),
        "error".to_string(),
        "-show_entries".to_string(),
        "format=duration:stream=codec_type".to_string(),
        "-of".to_string(),
        "json".to_string(),
        video_path.to_string_lossy().into_owned(),
    ]
}

pub fn build_ffmpeg_frame_cover_args(
    video_path: &std::path::Path,
    cover_jpg_path: &std::path::Path,
) -> Vec<String> {
    vec![
        "-y".to_string(),
        "-ss".to_string(),
        "00:00:01".to_string(),
        "-i".to_string(),
        video_path.to_string_lossy().into_owned(),
        "-frames:v".to_string(),
        "1".to_string(),
        "-q:v".to_string(),
        "2".to_string(),
        cover_jpg_path.to_string_lossy().into_owned(),
    ]
}

/// `-c copy` no primeiro stream de áudio: o container não entra no hash.
pub fn build_ffmpeg_audio_hash_args(audio_path: &std::path::Path) -> Vec<String> {
    let input = audio_path.to_string_lossy().into_owned();
    [
        "-v", "error", "-i", &input, "-map", "0:a:0", "-c", "copy", "-f", "hash", "-",
    ]
    .map(String::from)
    .to_vec()
}

pub fn parse_audio_hash_output(output: &str) -> ArgyResult<String> {
    output
        .lines()
        .find_map(|line| line.trim().strip_prefix("SHA256="))
        .filter(|hash| hash.len() == 64 && hash.chars().all(|ch| ch.is_ascii_hexdigit()))
        .map(str::to_ascii_lowercase)
        .ok_or_else(|| ArgyError::Internal("O ffmpeg não retornou o hash do áudio.".to_string()))
}

pub fn build_ffmpeg_audio_conversion_args(spec: &AudioConversionSpec) -> Vec<String> {
    let mut args = vec![
        "-y".to_string(),
        "-i".to_string(),
        spec.input_video_path.to_string_lossy().into_owned(),
    ];

    let has_cover = spec.cover_jpg_path.as_ref().is_some_and(|p| p.exists())
        && spec.audio_format != AudioOutputFormat::Opus;

    if let (true, Some(cover)) = (has_cover, &spec.cover_jpg_path) {
        args.push("-i".to_string());
        args.push(cover.to_string_lossy().into_owned());
        args.extend([
            "-map".to_string(),
            "0:a:0".to_string(),
            "-map".to_string(),
            "1:0".to_string(),
            "-c:v".to_string(),
            "mjpeg".to_string(),
            "-disposition:v".to_string(),
            "attached_pic".to_string(),
        ]);
    } else {
        args.push("-vn".to_string());
    }

    let bitrate = format!("{}k", spec.bitrate_kbps);
    match spec.audio_format {
        AudioOutputFormat::Mp3 => {
            args.extend(["-c:a".into(), "libmp3lame".into(), "-b:a".into(), bitrate]);
            if has_cover {
                args.extend(["-id3v2_version".into(), "3".into()]);
            }
        }
        AudioOutputFormat::M4a => {
            args.extend(["-c:a".into(), "aac".into(), "-b:a".into(), bitrate]);
        }
        AudioOutputFormat::Opus => {
            args.extend(["-c:a".into(), "libopus".into(), "-b:a".into(), bitrate]);
        }
        AudioOutputFormat::Flac => {
            args.extend(["-c:a".into(), "flac".into()]);
        }
    }

    args.extend([
        "-metadata".to_string(),
        format!("title={}", spec.title),
        "-metadata".to_string(),
        format!("artist={}", spec.author),
        spec.output_audio_path.to_string_lossy().into_owned(),
    ]);

    args
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use super::{
        build_ffmpeg_audio_conversion_args, build_yt_dlp_temp_video_download_args,
        AudioConversionSpec,
    };
    use crate::media_domain::AudioOutputFormat;

    #[test]
    fn hashes_only_the_audio_stream_and_reads_the_digest() {
        let args = super::build_ffmpeg_audio_hash_args(&PathBuf::from("a.mp3"));
        assert!(args
            .windows(4)
            .any(|w| w == ["-map", "0:a:0", "-c", "copy"]));
        let digest = "AB".repeat(32);
        let parsed = super::parse_audio_hash_output(&format!("SHA256={digest}\n"));
        assert_eq!(parsed.expect("digest"), digest.to_lowercase());
        assert!(super::parse_audio_hash_output("SHA256=123").is_err());
        assert!(super::parse_audio_hash_output("").is_err());
    }

    #[test]
    fn yt_dlp_keeps_its_warnings_for_the_diagnostics() {
        let download = build_yt_dlp_temp_video_download_args("u", &PathBuf::from("o"), None);
        let probe = super::build_yt_dlp_playlist_probe_args("u");
        assert!(!download
            .iter()
            .chain(&probe)
            .any(|arg| arg == "--no-warnings"));
    }

    #[test]
    fn passes_ffmpeg_location_to_yt_dlp_when_provided() {
        let args = build_yt_dlp_temp_video_download_args(
            "https://youtu.be/demo",
            &PathBuf::from("staging/temp.%(ext)s"),
            Some(&PathBuf::from("staging/.tools")),
        );
        assert!(args
            .windows(2)
            .any(|w| w == ["--ffmpeg-location", "staging/.tools"]));
    }

    #[test]
    fn builds_flac_lossless_and_mp3_bitrate_commands_with_metadata() {
        let mp3 = build_ffmpeg_audio_conversion_args(&AudioConversionSpec {
            input_video_path: PathBuf::from("tmp.mp4"),
            output_audio_path: PathBuf::from("out.mp3"),
            cover_jpg_path: None,
            title: "Minha Faixa".into(),
            author: "Autor".into(),
            audio_format: AudioOutputFormat::Mp3,
            bitrate_kbps: 320,
        });
        assert!(mp3.windows(2).any(|w| w == ["libmp3lame", "-b:a"]));
        assert!(mp3.contains(&"320k".to_string()));
        assert!(mp3.contains(&"title=Minha Faixa".to_string()));

        let flac = build_ffmpeg_audio_conversion_args(&AudioConversionSpec {
            input_video_path: PathBuf::from("tmp.mp4"),
            output_audio_path: PathBuf::from("out.flac"),
            cover_jpg_path: None,
            title: "Lossless".into(),
            author: "Autor".into(),
            audio_format: AudioOutputFormat::Flac,
            bitrate_kbps: 320,
        });
        assert!(flac.contains(&"flac".to_string()));
        assert!(!flac.contains(&"-b:a".to_string()));
    }
}
