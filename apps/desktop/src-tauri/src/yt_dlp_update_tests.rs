use std::path::PathBuf;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use sha2::{Digest, Sha256};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::yt_dlp_release::{
    find_sha256_checksum, release_asset_name, sha256_of_file, LATEST_RELEASE_URL,
};
use crate::yt_dlp_runner::YT_DLP_IN_USE;
use crate::yt_dlp_update::{managed_yt_dlp_path, release_client, YtDlpUpdater};

const NEW_BINARY: &[u8] = b"novo yt-dlp";
const DAY_MS: i64 = 24 * 60 * 60 * 1000;

// A trava de execução é global: os testes que a usam rodam um por vez.
static SERIAL: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());

fn digest(content: &[u8]) -> String {
    Sha256::digest(content)
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect()
}

fn sums(content: &[u8]) -> Vec<u8> {
    let other = "0".repeat(64);
    format!(
        "{other}  outro\n{}  {}\n",
        digest(content),
        release_asset_name()
    )
    .into_bytes()
}

/// Responde por nome de arquivo e registra o que foi pedido.
async fn serve(checksums: Vec<u8>, binary: Vec<u8>) -> (String, Arc<Mutex<Vec<String>>>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    let requests = Arc::new(Mutex::new(Vec::new()));
    let seen = Arc::clone(&requests);
    tokio::spawn(async move {
        while let Ok((mut socket, _)) = listener.accept().await {
            let mut buffer = [0u8; 1024];
            let read = socket.read(&mut buffer).await.unwrap_or(0);
            let request = String::from_utf8_lossy(&buffer[..read]).to_string();
            let is_sums = request.contains("SHA2-256SUMS");
            seen.lock()
                .expect("requests")
                .push(if is_sums { "sums" } else { "binary" }.to_string());
            let body = if is_sums { &checksums } else { &binary };
            let head = format!(
                "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                body.len()
            );
            let _ = socket.write_all(head.as_bytes()).await;
            let _ = socket.write_all(body).await;
        }
    });
    (format!("http://{address}"), requests)
}

struct Fixture {
    root: PathBuf,
    now: Arc<AtomicI64>,
}

impl Fixture {
    fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_ytdlp_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        std::fs::write(root.join("bundled"), b"antigo").expect("bundled");
        Self {
            root,
            now: Arc::new(AtomicI64::new(10 * DAY_MS)),
        }
    }

    fn managed(&self) -> PathBuf {
        managed_yt_dlp_path(&self.root)
    }

    fn updater(&self, base_url: &str) -> Arc<YtDlpUpdater> {
        let (managed, bundled) = (self.managed(), self.root.join("bundled"));
        let now = Arc::clone(&self.now);
        let current = move || {
            Some(if managed.exists() {
                managed.clone()
            } else {
                bundled.clone()
            })
        };
        Arc::new(YtDlpUpdater::new(
            reqwest::Client::new(),
            base_url,
            self.managed(),
            Box::new(current),
            Box::new(move || now.load(Ordering::SeqCst)),
        ))
    }

    fn leftovers(&self) -> usize {
        std::fs::read_dir(self.root.join("tools")).map_or(0, |dir| {
            dir.flatten()
                .filter(|entry| {
                    let name = entry.file_name().to_string_lossy().into_owned();
                    name.ends_with(".update") || name == "SHA2-256SUMS"
                })
                .count()
        })
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn count(requests: &Mutex<Vec<String>>, kind: &str) -> usize {
    let seen = requests.lock().expect("requests");
    seen.iter().filter(|request| *request == kind).count()
}

#[test]
fn reads_the_checksum_of_the_right_asset() {
    let hash = "A".repeat(64);
    let list = format!("{hash} *yt-dlp.exe\n123  yt-dlp\n");

    assert_eq!(
        find_sha256_checksum(&list, "yt-dlp.exe"),
        Some(hash.to_lowercase())
    );
    assert_eq!(find_sha256_checksum(&list, "yt-dlp"), None);
    assert_eq!(find_sha256_checksum(&list, "yt-dlp_linux"), None);
    assert!(LATEST_RELEASE_URL.starts_with("https://"));
}

#[tokio::test]
async fn installs_a_verified_release_and_checks_again_only_after_a_day() {
    let _serial = SERIAL.lock().await;
    let fx = Fixture::new("install");
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;
    let updater = fx.updater(&url);

    updater.update_if_due().await.expect("update");

    assert_eq!(std::fs::read(fx.managed()).expect("managed"), NEW_BINARY);
    assert_eq!(
        sha256_of_file(&fx.managed()).expect("hash"),
        digest(NEW_BINARY)
    );
    assert_eq!(fx.leftovers(), 0);
    updater.update_if_due().await.expect("same day");
    assert_eq!(count(&requests, "sums"), 1);

    fx.now.fetch_add(DAY_MS, Ordering::SeqCst);
    updater.update_if_due().await.expect("next day");
    assert_eq!(count(&requests, "sums"), 2);
    assert_eq!(count(&requests, "binary"), 1, "já está em dia");

    fx.now.store(0, Ordering::SeqCst);
    updater.update_if_due().await.expect("clock went back");
    assert_eq!(count(&requests, "sums"), 3);
}

#[tokio::test]
async fn rejects_a_binary_that_does_not_match_and_waits_before_retrying() {
    let _serial = SERIAL.lock().await;
    let fx = Fixture::new("mismatch");
    let (url, requests) = serve(sums(NEW_BINARY), b"adulterado".to_vec()).await;
    let updater = fx.updater(&url);

    assert!(updater.update_if_due().await.is_err());

    assert!(!fx.managed().exists());
    assert_eq!(fx.leftovers(), 0);
    updater.update_if_due().await.expect("backoff");
    assert_eq!(count(&requests, "sums"), 1);
}

// Segurar a trava durante o await é o próprio cenário: um yt-dlp rodando.
#[allow(clippy::await_holding_lock)]
#[tokio::test]
async fn never_swaps_while_a_yt_dlp_is_running() {
    let _serial = SERIAL.lock().await;
    let fx = Fixture::new("in_use");
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;
    let updater = fx.updater(&url);

    let running = YT_DLP_IN_USE.read().expect("lock");
    updater.update_if_due().await.expect("staged");
    assert!(!fx.managed().exists());
    drop(running);
    updater.update_if_due().await.expect("swap");

    assert_eq!(std::fs::read(fx.managed()).expect("managed"), NEW_BINARY);
    assert_eq!(count(&requests, "binary"), 1, "não baixa de novo");
}

#[tokio::test]
async fn a_slow_release_does_not_hold_the_download() {
    let _serial = SERIAL.lock().await;
    let fx = Fixture::new("slow");
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let url = format!("http://{}", listener.local_addr().expect("address"));
    let updater = fx.updater(&url);

    let started = std::time::Instant::now();
    updater.ensure_current(Duration::from_millis(100)).await;

    assert!(started.elapsed() < Duration::from_secs(5));
    assert!(!fx.managed().exists());
}

#[tokio::test]
async fn the_release_client_refuses_plain_http() {
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;

    let client = release_client().expect("client");
    let response = client.get(format!("{url}/x")).send().await;

    assert!(response.is_err());
    assert!(requests.lock().expect("requests").is_empty());
}
