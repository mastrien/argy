//! Entradas sem áudio: faixas que só o celular tem.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;

use crate::media_domain::{AudioOutputFormat, MediaCategory, MediaSourceProvider};
use crate::media_metadata::{edit_media_metadata, MediaMetadataEdit, MetadataEditLocks};
use crate::media_padding::PlaybackPadding;
use crate::sync_protocol::{SyncChanges, SyncTrack};
use crate::sync_tests::{playlist, Fixture};

fn entry(id: &str) -> SyncTrack {
    SyncTrack {
        id: id.to_string(),
        title: "  Só no celular ".to_string(),
        author: "Autor".to_string(),
        source_url: "https://youtu.be/x".to_string(),
        source_provider: MediaSourceProvider::Youtube,
        duration_seconds: 100,
        category: MediaCategory::Podcast,
        is_category_manual: true,
        audio_format: AudioOutputFormat::M4a,
        bitrate_kbps: 192,
        audio_hash: Some("A".repeat(64)),
        playback_start_seconds: 3,
        playback_end_seconds: Some(80),
        last_position_seconds: 12,
        last_played_at_epoch_ms: None,
        created_at_epoch_ms: 9,
        has_audio: true,
        has_cover: true,
    }
}

fn create(fx: &Fixture, tracks: Vec<SyncTrack>) {
    let changes = SyncChanges {
        new_tracks: tracks,
        ..SyncChanges::default()
    };
    fx.db.apply_sync_changes(&changes).expect("apply");
}

#[test]
fn creates_entries_without_audio_that_playlists_can_use() {
    let fx = Fixture::new("entries");
    let changes = SyncChanges {
        new_tracks: vec![entry("cel")],
        playlists: vec![playlist("p", &["cel"])],
        ..SyncChanges::default()
    };

    let report = fx.db.apply_sync_changes(&changes).expect("apply");
    let again = fx.db.apply_sync_changes(&changes).expect("again");

    assert_eq!((report.created_entries, again.created_entries), (1, 0));
    assert!(report.unknown_track_ids.is_empty());
    let snapshot = fx.db.build_sync_snapshot().expect("snapshot");
    let found = &snapshot.tracks[0];
    assert_eq!(found.title, "Só no celular");
    assert!(!found.has_audio && !found.has_cover);
    assert_eq!(found.audio_hash, Some("a".repeat(64)));
    assert_eq!(found.category, MediaCategory::Podcast);
    assert_eq!(
        (found.playback_start_seconds, found.playback_end_seconds),
        (3, Some(80))
    );
    assert_eq!(found.last_position_seconds, 12);
    assert_eq!(snapshot.playlists[0].track_ids, ["cel"]);
}

#[test]
fn only_entries_without_audio_can_be_removed() {
    let fx = Fixture::new("remove_entries");
    fx.add_track("com-audio", true);
    // O arquivo sumiu do disco, mas o registro não é uma entrada sem áudio.
    fx.add_track("arquivo-sumiu", false);
    create(&fx, vec![entry("vazia")]);
    let changes = SyncChanges {
        removed_entry_ids: ["com-audio", "arquivo-sumiu", "vazia"]
            .map(String::from)
            .to_vec(),
        ..SyncChanges::default()
    };

    let report = fx.db.apply_sync_changes(&changes).expect("apply");

    assert_eq!(report.removed_entries, 1);
    assert!(fx.db.get_media_item("vazia").is_err());
    assert!(fx.db.get_media_item("com-audio").is_ok());
    assert!(fx.db.get_media_item("arquivo-sumiu").is_ok());
}

#[test]
fn a_new_entry_never_overwrites_a_track() {
    let fx = Fixture::new("no_overwrite");
    fx.add_track("a", true);
    let before = fx.db.get_media_item("a").expect("a");

    create(&fx, vec![entry("a")]);

    assert_eq!(fx.db.get_media_item("a").expect("a"), before);
}

#[test]
fn refuses_invalid_entries() {
    let fx = Fixture::new("invalid_entries");
    let breakers: [fn(&mut SyncTrack); 6] = [
        |track| track.title = " ".to_string(),
        |track| track.bitrate_kbps = 7,
        |track| track.audio_hash = Some("curto".to_string()),
        |track| track.source_url = "x".repeat(3000),
        |track| track.duration_seconds = u64::MAX,
        |track| track.created_at_epoch_ms = -1,
    ];
    for (index, breaker) in breakers.iter().enumerate() {
        let mut bad = entry("ruim");
        breaker(&mut bad);
        let changes = SyncChanges {
            new_tracks: vec![entry("boa"), bad],
            ..SyncChanges::default()
        };
        assert!(fx.db.apply_sync_changes(&changes).is_err(), "caso {index}");
    }
    assert!(fx.db.get_media_item("boa").is_err());
}

#[test]
fn renaming_an_entry_does_not_look_for_a_file() {
    let fx = Fixture::new("rename_entry");
    create(&fx, vec![entry("cel")]);
    let edit = MediaMetadataEdit {
        title: "Novo".to_string(),
        author: "Outra".to_string(),
        padding: fx
            .db
            .get_media_item("cel")
            .map(|item| PlaybackPadding {
                start_seconds: item.playback_start_seconds,
                end_seconds: item.playback_end_seconds,
            })
            .expect("cel"),
    };

    let saved = edit_media_metadata(&fx.db, &MetadataEditLocks::default(), "cel", &edit, |_| {
        panic!("não há arquivo para regravar")
    })
    .expect("edit");

    assert_eq!(
        (saved.title.as_str(), saved.author.as_str()),
        ("Novo", "Outra")
    );
}

#[tokio::test]
async fn tells_the_app_only_when_something_was_applied() {
    let fx = Fixture::new("notify");
    let applied = Arc::new(AtomicUsize::new(0));
    let counter = Arc::clone(&applied);
    let (_server, url, token) = fx.serve_with(Arc::new(move || {
        counter.fetch_add(1, Ordering::SeqCst);
    }));
    let client = reqwest::Client::new();
    let post = |body: &str| {
        client
            .post(format!("{url}/sync/apply"))
            .bearer_auth(&token)
            .body(body.to_string())
            .send()
    };

    client
        .get(format!("{url}/sync/snapshot"))
        .bearer_auth(&token)
        .send()
        .await
        .expect("snapshot");
    post("{").await.expect("invalid");
    assert_eq!(applied.load(Ordering::SeqCst), 0);

    post("{}").await.expect("valid");
    assert_eq!(applied.load(Ordering::SeqCst), 1);
}
