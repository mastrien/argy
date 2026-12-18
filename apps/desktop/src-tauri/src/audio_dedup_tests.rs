use std::path::{Path, PathBuf};
use std::sync::Arc;

use crate::audio_dedup::{
    find_duplicate_media, find_duplicate_media_by_link, remove_duplicate_media_by_link,
    resolve_media_source_info,
};
use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaSourceProvider, NewMediaItemRecord};

struct Fixture {
    root: PathBuf,
    db: Arc<LibraryDatabase>,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_dedup_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = Arc::new(LibraryDatabase::open_in_memory(&root.join("out")).expect("db"));
        Self { root, db }
    }

    fn add_with_source(
        &self,
        id: &str,
        audio: &str,
        provider: MediaSourceProvider,
        source_url: &str,
    ) -> PathBuf {
        let path = self.root.join(format!("{id}.mp3"));
        std::fs::write(&path, audio).expect("audio");
        let cover = self.root.join(format!("{id}.jpg"));
        std::fs::write(&cover, "jpg").expect("cover");
        self.db
            .insert_media_item(NewMediaItemRecord {
                id: id.into(),
                title: id.to_uppercase(),
                author: "A".into(),
                source_url: source_url.into(),
                source_provider: provider,
                duration_seconds: 180,
                manual_category: None,
                audio_format: AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: path.to_string_lossy().into_owned(),
                cover_art_path: Some(cover.to_string_lossy().into_owned()),
                created_at_epoch_ms: 1,
            })
            .expect("insert");
        path
    }

    fn add(&self, id: &str, audio: &str) -> PathBuf {
        self.add_with_source(
            id,
            audio,
            MediaSourceProvider::Youtube,
            "https://youtu.be/x",
        )
    }

    fn ids(&self) -> Vec<String> {
        let mut ids: Vec<String> = self
            .db
            .list_media_items(Default::default())
            .expect("items")
            .into_iter()
            .map(|item| item.id)
            .collect();
        ids.sort();
        ids
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn content_hash(path: &Path) -> ArgyResult<String> {
    Ok(std::fs::read_to_string(path)?)
}

#[test]
fn resolves_canonical_source_key_and_skips_missing_or_unparseable_items() {
    let fx = Fixture::new("resolve");
    let path = fx.add_with_source(
        "a",
        "same",
        MediaSourceProvider::Youtube,
        "https://www.youtube.com/watch?v=abc123&list=PL9&index=2",
    );
    fx.add_with_source(
        "bad",
        "same",
        MediaSourceProvider::Youtube,
        "https://www.youtube.com/playlist?list=PL9",
    );

    let info = resolve_media_source_info(&fx.db, "a")
        .expect("resolve")
        .expect("info");
    assert_eq!(
        (info.source_key.as_str(), info.size_bytes),
        ("youtube:abc123", 4)
    );
    assert_eq!(resolve_media_source_info(&fx.db, "bad").expect("bad"), None);

    std::fs::remove_file(path).expect("remove");
    assert_eq!(
        resolve_media_source_info(&fx.db, "a").expect("missing"),
        None
    );
}

#[test]
fn finds_duplicate_by_canonical_link_across_variants_and_ignores_empty_entries() {
    let fx = Fixture::new("find_link");
    let yt_path = fx.add_with_source(
        "yt",
        "beat",
        MediaSourceProvider::Youtube,
        "https://youtu.be/song123?si=xyz",
    );
    fx.add_with_source(
        "drive",
        "beat",
        MediaSourceProvider::GoogleDrive,
        "https://drive.google.com/file/d/file_ABC-9/view?usp=sharing",
    );
    fx.add_with_source(
        "empty",
        "x",
        MediaSourceProvider::Youtube,
        "https://youtu.be/only_on_phone",
    );
    fx.db
        .with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET file_path = '' WHERE id = 'empty'",
                [],
            )?;
            Ok(())
        })
        .expect("empty entry");

    assert_eq!(
        find_duplicate_media_by_link(
            &fx.db,
            MediaSourceProvider::Youtube,
            "https://music.youtube.com/watch?v=song123&list=PL1",
        )
        .expect("yt")
        .map(|item| item.id)
        .as_deref(),
        Some("yt")
    );
    assert_eq!(
        find_duplicate_media_by_link(
            &fx.db,
            MediaSourceProvider::GoogleDrive,
            "https://drive.google.com/open?id=file_ABC-9",
        )
        .expect("drive")
        .map(|item| item.id)
        .as_deref(),
        Some("drive")
    );
    assert!(find_duplicate_media_by_link(
        &fx.db,
        MediaSourceProvider::Youtube,
        "https://www.youtube.com/watch?v=only_on_phone",
    )
    .expect("empty ignored")
    .is_none());

    std::fs::remove_file(yt_path).expect("remove");
    assert!(find_duplicate_media_by_link(
        &fx.db,
        MediaSourceProvider::Youtube,
        "https://youtu.be/song123",
    )
    .expect("missing file ignored")
    .is_none());
}

#[test]
fn removes_a_link_duplicate_and_moves_playlist_places_and_covers() {
    let fx = Fixture::new("remove");
    let kept = fx.add_with_source(
        "keep",
        "mp3-bytes",
        MediaSourceProvider::Youtube,
        "https://youtu.be/same_id",
    );
    let copy = fx.add_with_source(
        "copy",
        "flac",
        MediaSourceProvider::Youtube,
        "https://www.youtube.com/watch?v=same_id&list=PL1",
    );
    fx.db
        .with_connection(|conn| {
            conn.execute(
                "UPDATE media_items SET cover_art_path = NULL WHERE id = 'keep'",
                [],
            )?;
            Ok(())
        })
        .expect("no cover");
    for (playlist, tracks) in [("only-copy", vec!["copy"]), ("both", vec!["keep", "copy"])] {
        fx.db
            .create_playlist(playlist, playlist, 1)
            .expect("playlist");
        for track in tracks {
            fx.db.add_track_to_playlist(playlist, track).expect("track");
        }
    }

    let freed = remove_duplicate_media_by_link(&fx.db, "keep", "copy").expect("remove");

    assert_eq!(freed, 4);
    assert_eq!(fx.ids(), ["keep"]);
    assert!(kept.exists() && !copy.exists());
    let kept_cover = fx.db.get_media_item("keep").expect("kept").cover_art_path;
    assert!(kept_cover.is_some_and(|path| Path::new(&path).exists()));
    for playlist in ["only-copy", "both"] {
        let tracks = fx.db.list_playlist_tracks(playlist).expect("tracks");
        assert_eq!(tracks.len(), 1, "{playlist}");
        assert_eq!(tracks[0].id, "keep");
    }
}

#[test]
fn refuses_to_delete_when_links_differ_or_kept_file_is_missing() {
    let fx = Fixture::new("refuse");
    let kept = fx.add("keep", "beat");
    let copy = fx.add("copy", "beat");
    fx.add_with_source(
        "other",
        "beat",
        MediaSourceProvider::Youtube,
        "https://youtu.be/other_id",
    );

    assert!(remove_duplicate_media_by_link(&fx.db, "keep", "other").is_err());
    assert!(remove_duplicate_media_by_link(&fx.db, "keep", "keep").is_err());
    std::fs::remove_file(kept).expect("remove kept");
    assert!(remove_duplicate_media_by_link(&fx.db, "keep", "copy").is_err());
    assert!(copy.exists());
    assert_eq!(fx.ids().len(), 3);
}

#[test]
fn hash_duplicate_finder_still_matches_for_music_packages() {
    let fx = Fixture::new("package_hash");
    fx.add("legacy", "beat");

    let found = find_duplicate_media(&fx.db, "beat", AudioOutputFormat::Mp3, 181, &content_hash)
        .expect("find")
        .map(|item| item.id);
    assert_eq!(found.as_deref(), Some("legacy"));
}
