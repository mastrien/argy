use std::net::{Ipv4Addr, TcpListener};
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{json, Value};

use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    AudioOutputFormat, MediaCategory, MediaSourceProvider, NewMediaItemRecord,
};
use crate::sync_commands::SyncService;
use crate::sync_protocol::{SyncChanges, SyncPlaylist, SyncTrackChange};
use crate::sync_server::{start_sync_server, SyncServer};

struct Fixture {
    root: PathBuf,
    db: Arc<LibraryDatabase>,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_sync_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = LibraryDatabase::open(&root.join("db.sqlite3"), &root).expect("db");
        Self {
            root,
            db: Arc::new(db),
        }
    }

    fn add_track(&self, id: &str, has_file: bool) {
        let file = self.root.join(format!("{id}.mp3"));
        if has_file {
            std::fs::write(&file, "audio").expect("audio");
        }
        self.db
            .insert_media_item(NewMediaItemRecord {
                id: id.to_string(),
                title: format!("Faixa {id}"),
                author: "Autor".to_string(),
                source_url: format!("https://youtu.be/{id}"),
                source_provider: MediaSourceProvider::Youtube,
                duration_seconds: 100,
                manual_category: None,
                audio_format: AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: file.to_string_lossy().into_owned(),
                cover_art_path: None,
                created_at_epoch_ms: 1,
            })
            .expect("insert");
    }

    fn serve(&self) -> (SyncServer, String, String) {
        let server =
            start_sync_server(Arc::clone(&self.db), ([127, 0, 0, 1], 0).into()).expect("server");
        let url = format!("http://127.0.0.1:{}", server.port);
        let token = self.db.get_sync_config().expect("config").token;
        (server, url, token)
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn change(id: &str, title: &str) -> SyncTrackChange {
    SyncTrackChange {
        id: id.to_string(),
        title: title.to_string(),
        author: "Outro".to_string(),
        category: MediaCategory::Podcast,
        is_category_manual: true,
        playback_start_seconds: 5,
        playback_end_seconds: Some(90),
        last_position_seconds: 42,
    }
}

fn playlist(id: &str, track_ids: &[&str]) -> SyncPlaylist {
    SyncPlaylist {
        id: id.to_string(),
        name: "Viagem".to_string(),
        created_at_epoch_ms: 7,
        track_ids: track_ids.iter().map(|id| (*id).to_string()).collect(),
    }
}

async fn send(request: reqwest::RequestBuilder, token: &str) -> (u16, Value) {
    let response = request.bearer_auth(token).send().await.expect("response");
    let status = response.status().as_u16();
    let body = response.text().await.expect("body");
    (status, serde_json::from_str(&body).expect("json"))
}

#[tokio::test]
async fn refuses_every_route_without_the_current_token() {
    let fx = Fixture::new("auth");
    fx.add_track("a", true);
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();
    let wrong = "0".repeat(token.len());

    for path in ["/sync/info", "/sync/snapshot"] {
        let (status, body) = send(client.get(format!("{url}{path}")), &wrong).await;
        assert_eq!(status, 401);
        assert!(body.get("tracks").is_none());
    }
    let anonymous = client.get(format!("{url}/sync/info")).send().await;
    assert_eq!(anonymous.expect("anonymous").status().as_u16(), 401);
    let body = json!({ "removedPlaylistIds": ["p"] });
    fx.db.create_playlist("p", "Fica", 1).expect("playlist");
    let apply = client
        .post(format!("{url}/sync/apply"))
        .body(body.to_string());
    assert_eq!(send(apply, &wrong).await.0, 401);
    assert_eq!(fx.db.list_playlists().expect("list").len(), 1);

    fx.db.reset_sync_token().expect("reset");
    let (status, _) = send(client.get(format!("{url}/sync/info")), &token).await;
    assert_eq!(status, 401, "o token antigo deixa de valer na hora");
}

#[tokio::test]
async fn serves_the_library_and_applies_changes_over_http() {
    let fx = Fixture::new("roundtrip");
    fx.add_track("a", true);
    fx.add_track("b", false);
    fx.db.set_audio_hash("a", &"f".repeat(64)).expect("hash");
    fx.db.create_playlist("p1", "Antiga", 1).expect("playlist");
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();

    let changes = SyncChanges {
        tracks: vec![change("a", "  Novo título "), change("sumiu", "x")],
        playlists: vec![playlist("p2", &["b", "sumiu", "a"])],
        removed_playlist_ids: vec!["p1".to_string()],
    };
    let apply = client
        .post(format!("{url}/sync/apply"))
        .body(serde_json::to_vec(&changes).expect("changes"));
    let (status, report) = send(apply, &token).await;
    assert_eq!(status, 200);
    assert_eq!(report["updatedTracks"], 1);
    assert_eq!(report["removedPlaylists"], 1);
    assert_eq!(report["unknownTrackIds"], json!(["sumiu"]));

    let (status, snapshot) = send(client.get(format!("{url}/sync/snapshot")), &token).await;
    assert_eq!(status, 200);
    let tracks = snapshot["tracks"].as_array().expect("tracks");
    let a = tracks.iter().find(|track| track["id"] == "a").expect("a");
    assert_eq!(a["title"], "Novo título");
    assert_eq!(a["category"], "podcast");
    assert_eq!(a["isCategoryManual"], true);
    assert_eq!(a["playbackStartSeconds"], 5);
    assert_eq!(a["playbackEndSeconds"], 90);
    assert_eq!(a["lastPositionSeconds"], 42);
    assert_eq!(a["hasAudio"], true);
    assert_eq!(a["audioHash"], "f".repeat(64));
    let b = tracks.iter().find(|track| track["id"] == "b").expect("b");
    assert_eq!(b["hasAudio"], false);
    assert_eq!(snapshot["playlists"].as_array().expect("lists").len(), 1);
    assert_eq!(snapshot["playlists"][0]["trackIds"], json!(["b", "a"]));
}

#[tokio::test]
async fn answers_bad_requests_without_changing_anything() {
    let fx = Fixture::new("invalid");
    fx.add_track("a", true);
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();
    let apply = format!("{url}/sync/apply");

    let broken = client.post(&apply).body("{");
    assert_eq!(send(broken, &token).await.0, 400);
    let huge = client.post(&apply).body(vec![b' '; 17 * 1024 * 1024]);
    assert_eq!(send(huge, &token).await.0, 400);
    let unknown = client.get(format!("{url}/outra"));
    assert_eq!(send(unknown, &token).await.0, 404);
    assert_eq!(fx.db.get_media_item("a").expect("a").title, "Faixa a");
}

#[test]
fn an_invalid_item_rejects_the_whole_batch() {
    let fx = Fixture::new("atomic");
    fx.add_track("a", true);
    let mut bad_range = change("a", "Cortes");
    bad_range.playback_end_seconds = Some(5);
    let batches = [
        vec![change("a", "Válida"), change("a", "  ")],
        vec![change("a", "Válida"), change("a", &"x".repeat(501))],
        vec![change("a", "Válida"), change("", "Sem id")],
        vec![change("a", "Válida"), bad_range],
    ];
    for tracks in batches {
        let changes = SyncChanges {
            tracks,
            ..SyncChanges::default()
        };
        assert!(fx.db.apply_sync_changes(&changes).is_err());
    }
    let repeated = SyncChanges {
        tracks: vec![change("a", "Válida")],
        playlists: vec![playlist("p", &["a", "a"])],
        ..SyncChanges::default()
    };
    assert!(fx.db.apply_sync_changes(&repeated).is_err());
    assert_eq!(fx.db.get_media_item("a").expect("a").title, "Faixa a");
}

#[test]
fn keeps_one_identity_and_a_secret_token_per_library() {
    let fx = Fixture::new("config");
    let first = fx.db.get_sync_config().expect("config");
    assert!(!first.is_enabled, "o servidor vem desligado");
    assert_eq!(first.token.len(), 64);

    fx.db.reset_sync_token().expect("reset");

    let second = fx.db.get_sync_config().expect("config");
    assert_eq!(second.server_id, first.server_id);
    assert_ne!(second.token, first.token);
    let other = Fixture::new("config_other");
    assert_ne!(
        other.db.get_sync_config().expect("other").token,
        first.token
    );
}

#[test]
fn turns_the_server_on_and_off_and_remembers_the_choice() {
    let fx = Fixture::new("service");
    let service = SyncService::new(Arc::clone(&fx.db), Ipv4Addr::LOCALHOST);
    service.resume().expect("resume");
    assert_eq!(service.status().expect("status").port, None);

    // Porta ocupada: não fica ligado pela metade.
    let busy = TcpListener::bind(("127.0.0.1", 0)).expect("busy");
    let port = busy.local_addr().expect("addr").port();
    fx.db
        .with_connection(|conn| {
            conn.execute("UPDATE sync_server SET port = ?1", [port])?;
            Ok(())
        })
        .expect("port");
    assert!(service.set_enabled(true).is_err());
    assert!(!service.status().expect("status").is_enabled);

    drop(busy);
    let on = service.set_enabled(true).expect("on");
    assert_eq!((on.is_enabled, on.port), (true, Some(port)));
    let off = service.set_enabled(false).expect("off");
    assert_eq!((off.is_enabled, off.port), (false, None));
    assert!(
        TcpListener::bind(("127.0.0.1", port)).is_ok(),
        "porta liberada"
    );
}
