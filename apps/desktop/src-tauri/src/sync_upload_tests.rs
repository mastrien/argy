//! O caminho inverso: o PC pede e o celular envia.

use std::io::{Read, Write};
use std::net::{Ipv4Addr, TcpStream};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::Duration;

use serde_json::{json, Value};

use crate::sync_commands::SyncService;
use crate::sync_server::OnApplied;
use crate::sync_tests::Fixture;
use crate::sync_upload::{settle_interrupted_uploads, MAX_COVER_BYTES};

struct Phone {
    url: String,
    token: String,
    client: reqwest::Client,
}

impl Phone {
    async fn put(&self, path: &str, content_type: &str, body: &[u8]) -> u16 {
        let request = self
            .client
            .put(format!("{}/sync/media/{path}", self.url))
            .bearer_auth(&self.token)
            .header("content-type", content_type)
            .body(body.to_vec());
        request.send().await.expect("put").status().as_u16()
    }

    async fn report(&self, missing: &[&str]) -> Value {
        let body = json!({ "missingAudio": missing }).to_string();
        let request = self
            .client
            .post(format!("{}/sync/requests", self.url))
            .bearer_auth(&self.token)
            .body(body);
        let text = request
            .send()
            .await
            .expect("post")
            .text()
            .await
            .expect("body");
        serde_json::from_str(&text).expect("json")
    }
}

/// `a` é uma entrada sem áudio; `b` tem arquivo.
fn library(name: &str) -> Fixture {
    let fx = Fixture::new(name);
    fx.add_track("a", false);
    fx.add_track("b", true);
    fx.db
        .with_connection(|conn| {
            conn.execute("UPDATE media_items SET file_path = '' WHERE id = 'a'", [])?;
            Ok(())
        })
        .expect("entry");
    fx
}

fn phone(url: String, token: String) -> Phone {
    Phone {
        url,
        token,
        client: reqwest::Client::new(),
    }
}

fn statuses(fx: &Fixture) -> Vec<(String, String)> {
    let overview = fx.db.peer_overview().expect("overview");
    overview
        .requests
        .into_iter()
        .map(|request| (request.id, request.status))
        .collect()
}

fn ids(tracks: &[crate::sync_requests::PeerTrack]) -> Vec<&str> {
    tracks.iter().map(|track| track.id.as_str()).collect()
}

fn hidden_files(fx: &Fixture) -> usize {
    std::fs::read_dir(&fx.root)
        .expect("dir")
        .filter_map(Result::ok)
        .filter(|entry| entry.file_name().to_string_lossy().starts_with('.'))
        .count()
}

#[tokio::test]
async fn shows_what_is_missing_on_each_side_and_takes_requests() {
    let fx = library("overview");
    let (_server, url, token) = fx.serve();
    let phone = phone(url, token);

    let before = fx.db.peer_overview().expect("overview");
    assert_eq!(ids(&before.only_on_phone), ["a"]);
    assert!(before.only_on_computer.is_empty());

    for refused in ["b", "sumiu"] {
        assert!(fx.db.request_peer_track(refused).is_err(), "{refused}");
    }
    fx.db.request_peer_track("a").expect("request");
    assert_eq!(statuses(&fx), [("a".into(), "pending".into())]);
    assert!(fx.db.peer_overview().expect("o").only_on_phone.is_empty());

    assert_eq!(phone.report(&["b"]).await["requested"], json!(["a"]));
    let after = fx.db.peer_overview().expect("overview");
    assert_eq!(ids(&after.only_on_computer), ["b"]);

    fx.db.forget_peer_request("a").expect("forget");
    // O celular também não tem: não há o que pedir a ele.
    assert_eq!(phone.report(&["a"]).await["requested"], json!([]));
    assert!(fx.db.peer_overview().expect("o").only_on_phone.is_empty());
}

#[tokio::test]
async fn a_requested_file_fills_the_entry() {
    let fx = library("upload");
    let changes = Arc::new(AtomicUsize::new(0));
    let counter = Arc::clone(&changes);
    let on_applied: OnApplied = Arc::new(move || {
        counter.fetch_add(1, Ordering::SeqCst);
    });
    let (_server, url, token) = fx.serve_with(on_applied);
    let phone = phone(url, token);
    let audio: Vec<u8> = (0..200_000u32).map(|i| (i % 251) as u8).collect();
    fx.db.request_peer_track("a").expect("request");

    assert_eq!(phone.put("a/cover", "image/png", b"capa").await, 200);
    assert_eq!(phone.put("a/audio", "audio/mp4", &audio).await, 200);

    let item = fx.db.get_media_item("a").expect("item");
    assert_eq!(item.audio_format.as_str(), "m4a");
    assert_eq!(std::fs::read(&item.file_path).expect("audio"), audio);
    assert!(
        item.file_path.ends_with("Faixa a_a.m4a"),
        "{}",
        item.file_path
    );
    let cover = item.cover_art_path.expect("cover");
    assert_eq!(std::fs::read(cover).expect("cover"), b"capa");
    assert_eq!(statuses(&fx), [("a".into(), "done".into())]);
    assert_eq!(fx.db.peer_overview().expect("o").requests[0].percent, 100);
    assert_eq!(changes.load(Ordering::SeqCst), 1);
    assert_eq!(hidden_files(&fx), 0);
    // Atendido: um segundo envio não troca o arquivo.
    assert_eq!(phone.put("a/audio", "audio/mp4", b"outro").await, 409);
}

#[tokio::test]
async fn takes_nothing_that_was_not_asked_for() {
    let fx = library("unasked");
    let (_server, url, token) = fx.serve();
    let phone = phone(url, token.clone());

    for path in ["a/audio", "b/audio", "sumiu/audio"] {
        assert_eq!(phone.put(path, "audio/mpeg", b"x").await, 409, "{path}");
    }
    assert_eq!(phone.put("a/cover", "image/png", b"x").await, 409);
    fx.db.request_peer_track("a").expect("request");
    assert_eq!(phone.put("a/audio", "video/mp4", b"x").await, 415);
    assert_eq!(phone.put("a/cover", "text/html", b"x").await, 415);
    let big = vec![0u8; usize::try_from(MAX_COVER_BYTES + 1).expect("size")];
    let stranger = Phone {
        token: "0".repeat(token.len()),
        ..self::phone(phone.url.clone(), token)
    };
    assert_eq!(stranger.put("a/audio", "audio/mpeg", b"x").await, 401);
    let too_big = phone
        .client
        .put(format!("{}/sync/media/a/cover", phone.url))
        .bearer_auth(&phone.token)
        .header("content-type", "image/png")
        .body(big)
        .send()
        .await;
    // Recusado antes de ler o corpo: o celular vê o 413 ou a conexão cortada.
    assert!(too_big.map_or(true, |response| response.status().as_u16() == 413));

    assert!(fx.db.get_media_item("a").expect("a").file_path.is_empty());
    assert_eq!(statuses(&fx), [("a".into(), "pending".into())]);
    assert_eq!(hidden_files(&fx), 0);
}

#[tokio::test]
async fn a_cut_upload_fails_the_request_and_leaves_no_file() {
    let fx = library("cut");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let head = format!(
        "PUT /sync/media/a/audio HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\
         Content-Type: audio/mpeg\r\nContent-Length: 50\r\n\r\nso um pedaco"
    );

    let mut stream = TcpStream::connect(("127.0.0.1", server.port)).expect("connect");
    stream
        .set_read_timeout(Some(Duration::from_secs(15)))
        .expect("timeout");
    stream.write_all(head.as_bytes()).expect("write");
    stream
        .shutdown(std::net::Shutdown::Write)
        .expect("half close");
    let mut answer = String::new();
    let _ = stream.read_to_string(&mut answer);

    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);
    assert!(fx.db.get_media_item("a").expect("a").file_path.is_empty());
    assert_eq!(hidden_files(&fx), 0);
    // Pedir de novo recomeça.
    fx.db.request_peer_track("a").expect("again");
    assert_eq!(statuses(&fx), [("a".into(), "pending".into())]);
}

#[test]
fn an_upload_left_behind_becomes_a_failure() {
    let fx = library("recover");
    fx.db.request_peer_track("a").expect("request");
    assert!(fx.db.begin_peer_upload("a").expect("begin"));
    assert!(!fx.db.begin_peer_upload("a").expect("twice"));
    assert!(fx.db.request_peer_track("a").is_err());

    fx.db.recover_peer_uploads().expect("recover");

    let request = &fx.db.peer_overview().expect("o").requests[0];
    assert_eq!(request.status, "failed");
    assert!(request.message.is_some());
}

fn half_sent(port: u16, token: &str) -> TcpStream {
    let head = format!(
        "PUT /sync/media/a/audio HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\
         Content-Type: audio/mpeg\r\nContent-Length: 8\r\n\r\nmeta"
    );
    let mut stream = TcpStream::connect(("127.0.0.1", port)).expect("connect");
    stream
        .set_read_timeout(Some(Duration::from_secs(15)))
        .expect("timeout");
    stream.write_all(head.as_bytes()).expect("write");
    stream
}

fn wait_until_receiving(fx: &Fixture) {
    for _ in 0..200 {
        if statuses(fx) == [("a".into(), "receiving".into())] && hidden_files(fx) == 1 {
            return;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    panic!("o envio não começou");
}

#[test]
fn an_arriving_file_cannot_be_cancelled_and_a_new_token_drops_it() {
    let fx = library("midway");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let mut stream = half_sent(server.port, &token);
    wait_until_receiving(&fx);

    assert!(fx.db.forget_peer_request("a").is_err());
    fx.db.reset_sync_token().expect("reset");
    stream.write_all(b"dade").expect("rest");
    let mut answer = String::new();
    let _ = stream.read_to_string(&mut answer);

    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);
    assert!(fx.db.get_media_item("a").expect("a").file_path.is_empty());
    assert_eq!(hidden_files(&fx), 0);
}

#[test]
fn turning_the_server_off_midway_leaves_nothing_behind() {
    let fx = library("switched_off");
    fx.db.set_sync_enabled(false).expect("off");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let _stream = half_sent(server.port, &token);
    wait_until_receiving(&fx);
    let service = SyncService::new(
        Arc::clone(&fx.db),
        Ipv4Addr::LOCALHOST,
        fx.root.join("covers"),
        Arc::new(|| {}),
    );
    // Outra janela, sem servidor próprio, não mexe no que está chegando.
    service.set_enabled(false).expect("disable");
    assert_eq!(hidden_files(&fx), 1);
    drop(server);

    settle_interrupted_uploads(&fx.db, &fx.root.join("covers")).expect("settle");

    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);
    assert_eq!(hidden_files(&fx), 0);
}

#[tokio::test]
async fn requests_that_can_no_longer_be_met_stop_waiting() {
    let fx = library("settled");
    let (_server, url, token) = fx.serve();
    let phone = phone(url, token);
    fx.db.request_peer_track("a").expect("request");

    assert_eq!(phone.report(&["a"]).await["requested"], json!([]));
    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);

    fx.db.request_peer_track("a").expect("again");
    fx.db
        .with_connection(|conn| {
            conn.execute("UPDATE media_items SET file_path = 'x' WHERE id = 'a'", [])?;
            Ok(())
        })
        .expect("filled");
    // Com áudio não há pedido, e a capa também não é aceita.
    assert_eq!(phone.put("a/cover", "image/png", b"x").await, 409);
    assert!(statuses(&fx).is_empty());

    let refused = phone.report(&["../x"]).await;
    assert!(refused.get("requested").is_none(), "{refused}");
}

#[test]
fn a_cover_arriving_as_the_token_changes_is_dropped() {
    let fx = library("cover_token");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let head = format!(
        "PUT /sync/media/a/cover HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\
         Content-Type: image/png\r\nContent-Length: 8\r\n\r\nmeta"
    );
    let mut stream = TcpStream::connect(("127.0.0.1", server.port)).expect("connect");
    stream
        .set_read_timeout(Some(Duration::from_secs(15)))
        .expect("timeout");
    stream.write_all(head.as_bytes()).expect("write");
    let covers = fx.root.join("covers");
    let arriving = || std::fs::read_dir(&covers).is_ok_and(|mut files| files.next().is_some());
    for _ in 0..200 {
        if arriving() {
            break;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    assert!(arriving());

    fx.db.reset_sync_token().expect("reset");
    stream.write_all(b"dade").expect("rest");
    let mut answer = String::new();
    let _ = stream.read_to_string(&mut answer);

    assert!(fx
        .db
        .get_media_item("a")
        .expect("a")
        .cover_art_path
        .is_none());
    assert!(!arriving(), "nada fica na pasta de capas");
}
