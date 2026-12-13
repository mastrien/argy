//! O servidor visto de fora, incluindo o que um aparelho hostil pode mandar.

use std::io::{Read, Write};
use std::net::TcpStream;
use std::time::{Duration, Instant};

use serde_json::{json, Value};

use crate::sync_protocol::SyncChanges;
use crate::sync_server::{MAX_BODY_BYTES, MAX_CONNECTIONS};
use crate::sync_tests::{change, playlist, Fixture};

async fn send(request: reqwest::RequestBuilder, token: &str) -> (u16, Value) {
    let response = request.bearer_auth(token).send().await.expect("response");
    let status = response.status().as_u16();
    let body = response.text().await.expect("body");
    (status, serde_json::from_str(&body).expect("json"))
}

fn open(port: u16, text: &str) -> TcpStream {
    let mut stream = TcpStream::connect(("127.0.0.1", port)).expect("connect");
    stream
        .set_read_timeout(Some(Duration::from_secs(15)))
        .expect("timeout");
    stream.write_all(text.as_bytes()).expect("write");
    stream
}

/// Tudo o que o servidor mandou até fechar.
fn answer(mut stream: TcpStream) -> String {
    let mut received = Vec::new();
    let _ = stream.read_to_end(&mut received);
    String::from_utf8_lossy(&received).into_owned()
}

fn apply_head(token: &str, length: u64) -> String {
    format!("POST /sync/apply HTTP/1.1\r\nAuthorization: Bearer {token}\r\nContent-Length: {length}\r\n\r\n")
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
        ..SyncChanges::default()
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
    let (server, url, token) = fx.serve();
    let client = reqwest::Client::new();

    let broken = client.post(format!("{url}/sync/apply")).body("{");
    assert_eq!(send(broken, &token).await.0, 400);
    let unknown = client.get(format!("{url}/outra"));
    assert_eq!(send(unknown, &token).await.0, 404);
    // Só os cabeçalhos: a recusa não espera o corpo.
    let huge = open(server.port, &apply_head(&token, MAX_BODY_BYTES + 1));
    assert!(answer(huge).starts_with("HTTP/1.1 413"));
    assert_eq!(fx.db.get_media_item("a").expect("a").title, "Faixa a");
}

#[test]
fn a_huge_declared_size_without_token_is_only_refused() {
    let fx = Fixture::new("hostile");
    let (server, _, token) = fx.serve();

    let attack = open(server.port, &apply_head("errado", 1_000_000_000_000_000));
    assert!(answer(attack).starts_with("HTTP/1.1 401"));

    let info = format!("GET /sync/info HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\r\n");
    assert!(answer(open(server.port, &info)).starts_with("HTTP/1.1 200"));
}

#[test]
fn stalled_connections_are_limited_dropped_and_never_hold_the_shutdown() {
    let fx = Fixture::new("stalled");
    let (server, _, token) = fx.serve();
    let port = server.port;
    let info = format!("GET /sync/info HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\r\n");

    let stalled: Vec<_> = (0..MAX_CONNECTIONS).map(|_| open(port, "GET")).collect();
    std::thread::sleep(Duration::from_millis(200));
    assert_eq!(answer(open(port, &info)), "", "sem vaga, fecha na hora");
    let started = Instant::now();
    for stream in stalled {
        assert_eq!(answer(stream), "");
    }
    assert!(
        started.elapsed() < Duration::from_secs(8),
        "cabeçalho tem prazo"
    );
    assert!(answer(open(port, &info)).starts_with("HTTP/1.1 200"));

    let waiting_body = open(port, &apply_head(&token, 500));
    std::thread::sleep(Duration::from_millis(200));
    let stopping = Instant::now();
    drop(server);
    assert!(stopping.elapsed() < Duration::from_secs(2));
    assert_eq!(answer(waiting_body), "");
    assert!(TcpStream::connect(("127.0.0.1", port)).is_err());
}

#[test]
fn changing_the_token_stops_an_apply_already_on_the_way() {
    let fx = Fixture::new("midway");
    fx.db.create_playlist("p", "Fica", 1).expect("playlist");
    let (server, _, token) = fx.serve();
    let body = r#"{"removedPlaylistIds":["p"]}"#;
    let mut stream = open(server.port, &apply_head(&token, body.len() as u64));
    std::thread::sleep(Duration::from_millis(200));

    fx.db.reset_sync_token().expect("reset");
    stream.write_all(body.as_bytes()).expect("body");

    assert!(answer(stream).starts_with("HTTP/1.1 401"));
    assert_eq!(fx.db.list_playlists().expect("list").len(), 1);
}

#[tokio::test]
async fn exchanges_listening_time_over_http() {
    let fx = Fixture::new("listening");
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();
    let record = json!({
        "day": "2026-12-01", "mediaId": "m1", "title": "T", "author": "A",
        "sourceProvider": "youtube", "category": "music", "listenedMs": 1500,
    });
    let body = json!({ "deviceId": "cel", "records": [record] }).to_string();
    let request = || {
        client
            .post(format!("{url}/sync/listening"))
            .body(body.clone())
    };

    assert_eq!(send(request(), &"0".repeat(token.len())).await.0, 401);
    assert!(fx.db.list_listening_time(None).expect("list").is_empty());
    let (status, reply) = send(request(), &token).await;

    assert_eq!(status, 200);
    assert_eq!(reply["records"], json!([]));
    let stored = fx.db.list_listening_time(None).expect("list");
    assert_eq!(stored.len(), 1);
    assert_eq!(stored[0].listened_ms, 1500);
}

#[tokio::test]
async fn sends_the_audio_of_a_track_only_with_the_token() {
    let fx = Fixture::new("media");
    fx.add_track("a", true);
    fx.add_track("b", false);
    // Maior que um pedaço, para passar por mais de uma escrita.
    let audio: Vec<u8> = (0..200_000u32).map(|i| (i % 251) as u8).collect();
    std::fs::write(fx.root.join("a.mp3"), &audio).expect("audio");
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();
    let get = |path: &str, token: &str| {
        client
            .get(format!("{url}/sync/media/{path}"))
            .bearer_auth(token)
            .send()
    };

    let response = get("a/audio", &token).await.expect("audio");
    assert_eq!(response.status().as_u16(), 200);
    assert_eq!(response.content_length(), Some(200_000));
    assert_eq!(response.bytes().await.expect("body").to_vec(), audio);

    let refused = get("a/audio", &"0".repeat(token.len())).await;
    assert_eq!(refused.expect("refused").status().as_u16(), 401);
    for missing in ["b/audio", "a/cover", "sumiu/audio"] {
        let response = get(missing, &token).await.expect("missing");
        assert_eq!(response.status().as_u16(), 404, "{missing}");
    }
}

#[tokio::test]
async fn refuses_an_id_that_would_become_a_path() {
    let fx = Fixture::new("unsafe_id");
    let (_server, url, token) = fx.serve();
    let client = reqwest::Client::new();

    for id in ["x/../..", "..", ".oculto", r"a\b", "C:x"] {
        let body = json!({ "playlists": [{
            "id": id, "name": "P", "createdAtEpochMs": 1, "trackIds": [],
        }] });
        let request = client
            .post(format!("{url}/sync/apply"))
            .body(body.to_string());
        assert_eq!(send(request, &token).await.0, 400, "{id}");
    }
    assert!(fx.db.list_playlists().expect("list").is_empty());
}
