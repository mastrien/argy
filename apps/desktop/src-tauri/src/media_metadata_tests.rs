use std::path::PathBuf;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaItem, MediaSourceProvider, NewMediaItemRecord};
use crate::media_metadata::{
    build_ffmpeg_retag_args, edit_media_metadata, AudioTagRewriteSpec, MediaMetadataEdit,
    MetadataEditLocks, MAX_METADATA_FIELD_CHARS,
};
use crate::media_padding::PlaybackPadding;

struct Fixture {
    root: PathBuf,
    db: LibraryDatabase,
    locks: MetadataEditLocks,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_retag_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        std::fs::write(root.join("song.mp3"), b"original").expect("audio");
        let db = LibraryDatabase::open_in_memory(&root).expect("db");
        db.insert_media_item(NewMediaItemRecord {
            id: "m1".into(),
            title: "Antigo".into(),
            author: "Banda".into(),
            source_url: "https://youtu.be/m1".into(),
            source_provider: MediaSourceProvider::Youtube,
            duration_seconds: 180,
            manual_category: None,
            audio_format: AudioOutputFormat::Mp3,
            bitrate_kbps: 320,
            file_path: root.join("song.mp3").to_string_lossy().into_owned(),
            cover_art_path: None,
            created_at_epoch_ms: 1,
        })
        .expect("insert");
        Self {
            root,
            db,
            locks: MetadataEditLocks::default(),
        }
    }

    fn edit(
        &self,
        title: &str,
        rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
    ) -> ArgyResult<MediaItem> {
        self.edit_window(title, PlaybackPadding::default(), rewrite)
    }

    fn edit_window(
        &self,
        title: &str,
        padding: PlaybackPadding,
        rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
    ) -> ArgyResult<MediaItem> {
        let edit = MediaMetadataEdit {
            title: title.to_string(),
            author: "Banda".to_string(),
            padding,
        };
        edit_media_metadata(&self.db, &self.locks, "m1", &edit, rewrite)
    }

    fn audio(&self) -> Vec<u8> {
        std::fs::read(self.root.join("song.mp3")).expect("audio")
    }

    fn file_count(&self) -> usize {
        std::fs::read_dir(&self.root).map_or(0, |entries| entries.count())
    }

    fn title(&self) -> String {
        self.db.get_media_item("m1").expect("item").title
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn write_output(content: &'static [u8]) -> impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()> {
    move |spec| Ok(std::fs::write(&spec.output_audio_path, content)?)
}

#[test]
fn replaces_the_file_and_updates_the_library_with_a_clean_title() {
    let fx = Fixture::new("ok");

    let item = fx
        .edit("  Novo\nNome\t ", write_output(b"retagged"))
        .expect("edit");

    assert_eq!(item.title, "Novo Nome");
    assert_eq!(fx.audio(), b"retagged");
    assert_eq!(fx.file_count(), 1);
}

#[test]
fn a_failed_or_empty_rewrite_keeps_the_original() {
    let fx = Fixture::new("fail");
    let partial_then_error = |spec: &AudioTagRewriteSpec| {
        std::fs::write(&spec.output_audio_path, b"half")?;
        Err(ArgyError::Internal("ffmpeg exit 1".into()))
    };

    assert!(fx.edit("Novo", partial_then_error).is_err());
    assert!(fx.edit("Novo", write_output(b"")).is_err());
    assert!(fx.edit("Novo", |_| Ok(())).is_err());

    assert_eq!(fx.audio(), b"original");
    assert_eq!(fx.file_count(), 1);
    assert_eq!(fx.title(), "Antigo");
}

#[test]
fn rejects_a_blank_title_and_a_missing_file() {
    let fx = Fixture::new("invalid");

    assert!(fx.edit(" \n ", write_output(b"x")).is_err());
    std::fs::remove_file(fx.root.join("song.mp3")).expect("remove");
    let missing = fx.edit("Novo", write_output(b"x"));

    assert!(matches!(missing, Err(ArgyError::NotFound(_))));
    assert_eq!(fx.title(), "Antigo");
}

#[test]
fn skips_the_rewrite_when_nothing_changed_and_limits_the_length() {
    let fx = Fixture::new("same");

    fx.edit("Antigo", |_| Err(ArgyError::Internal("não deveria".into())))
        .expect("unchanged");
    let long = "a".repeat(MAX_METADATA_FIELD_CHARS + 50);
    let item = fx.edit(&long, write_output(b"y")).expect("long");

    assert_eq!(item.title.chars().count(), MAX_METADATA_FIELD_CHARS);
}

#[test]
fn refuses_a_second_edit_of_the_same_track_and_releases_the_lock() {
    let fx = Fixture::new("lock");

    fx.edit("Primeiro", |spec| {
        assert!(fx.edit("Segundo", write_output(b"z")).is_err());
        Ok(std::fs::write(&spec.output_audio_path, b"first")?)
    })
    .expect("outer edit");

    fx.edit("Terceiro", write_output(b"third"))
        .expect("lock released");
    assert_eq!(fx.title(), "Terceiro");
}

#[test]
fn saves_the_playback_window_without_rewriting_and_rejects_a_bad_one() {
    let fx = Fixture::new("padding");
    let no_rewrite = |_: &AudioTagRewriteSpec| Err(ArgyError::Internal("não deveria".into()));
    let window = |start_seconds, end_seconds| PlaybackPadding {
        start_seconds,
        end_seconds,
    };

    let saved = fx
        .edit_window("Antigo", window(10, Some(120)), no_rewrite)
        .expect("padding only");
    assert_eq!(saved.playback_start_seconds, 10);
    assert_eq!(saved.playback_end_seconds, Some(120));
    assert_eq!(
        fx.db.list_media_items(Default::default()).expect("list")[0].playback_end_seconds,
        Some(120)
    );

    assert!(fx
        .edit_window("Novo", window(50, Some(40)), write_output(b"x"))
        .is_err());
    assert_eq!(fx.audio(), b"original");
    assert_eq!(fx.title(), "Antigo");

    let cleared = fx
        .edit_window("Antigo", window(0, None), no_rewrite)
        .expect("clear");
    assert_eq!(cleared.playback_end_seconds, None);
}

#[test]
fn retag_arguments_copy_streams_and_tag_both_levels() {
    let spec = |audio_format| AudioTagRewriteSpec {
        input_audio_path: "in".into(),
        output_audio_path: "out".into(),
        title: "T".into(),
        author: "A".into(),
        audio_format,
    };

    let mp3 = build_ffmpeg_retag_args(&spec(AudioOutputFormat::Mp3));
    let opus = build_ffmpeg_retag_args(&spec(AudioOutputFormat::Opus));

    assert!(mp3.windows(2).any(|pair| pair == ["-c", "copy"]));
    assert!(mp3
        .windows(4)
        .any(|args| args == ["-map", "0:a", "-map", "0:v?"]));
    assert!(mp3.windows(2).any(|pair| pair == ["-id3v2_version", "3"]));
    assert!(opus
        .windows(2)
        .any(|pair| pair == ["-metadata:s:a:0", "title=T"]));
    assert!(opus
        .windows(2)
        .any(|pair| pair == ["-metadata", "artist=A"]));
    assert!(!opus.contains(&"-id3v2_version".to_string()));
    assert_eq!(opus.last().map(String::as_str), Some("out"));
}
