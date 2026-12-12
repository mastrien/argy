use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::time::Duration;

use sha2::{Digest, Sha256};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::yt_dlp_release::{
    download_limited, find_sha256_checksum, release_asset_name, sha256_of_file, LATEST_RELEASE_URL,
};
use crate::yt_dlp_update::{
    managed_yt_dlp_path, refresh_before_download, release_client, remove_orphan_downloads,
    runs_on_this_machine, UpdaterHost, YtDlpUpdater,
};

const NEW_BINARY: &[u8] = b"novo yt-dlp";
const DAY_MS: i64 = 24 * 60 * 60 * 1000;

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
    in_use: &'static RwLock<()>,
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
            // Uma trava por teste: eles rodam em paralelo.
            in_use: Box::leak(Box::default()),
        }
    }

    fn managed(&self) -> PathBuf {
        managed_yt_dlp_path(&self.root)
    }

    fn updater(&self, base_url: &str) -> Arc<YtDlpUpdater> {
        self.updater_that(base_url, |_| true)
    }

    fn updater_that(&self, base_url: &str, can_run: fn(&Path) -> bool) -> Arc<YtDlpUpdater> {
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
            UpdaterHost {
                current_binary: Box::new(current),
                clock: Box::new(move || now.load(Ordering::SeqCst)),
                can_run: Box::new(can_run),
                in_use: self.in_use,
            },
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
    let fx = Fixture::new("in_use");
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;
    let updater = fx.updater(&url);

    let running = fx.in_use.read().expect("lock");
    updater.update_if_due().await.expect("staged");
    assert!(!fx.managed().exists());
    drop(running);
    updater.update_if_due().await.expect("swap");

    assert_eq!(std::fs::read(fx.managed()).expect("managed"), NEW_BINARY);
    assert_eq!(count(&requests, "binary"), 1, "não baixa de novo");
}

#[tokio::test]
async fn a_slow_release_does_not_hold_the_download() {
    let fx = Fixture::new("slow");
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let url = format!("http://{}", listener.local_addr().expect("address"));
    let updater = fx.updater(&url);

    let started = std::time::Instant::now();
    updater.ensure_current(Duration::from_millis(100)).await;

    assert!(started.elapsed() < Duration::from_secs(5));
    assert!(!fx.managed().exists());
    // A preparação travada já gastou o prazo: o próximo download não espera.
    let again = std::time::Instant::now();
    updater.ensure_current(Duration::from_millis(100)).await;
    assert!(
        again.elapsed() < Duration::from_millis(60),
        "{:?}",
        again.elapsed()
    );
}

#[tokio::test]
async fn the_release_client_refuses_plain_http() {
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;

    let client = release_client().expect("client");
    let response = client.get(format!("{url}/x")).send().await;

    assert!(response.is_err());
    assert!(requests.lock().expect("requests").is_empty());
}

#[tokio::test]
#[allow(clippy::await_holding_lock)]
async fn a_staged_file_changed_on_disk_is_never_installed() {
    let fx = Fixture::new("tampered");
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;
    let updater = fx.updater(&url);
    let running = fx.in_use.read().expect("lock");
    updater.update_if_due().await.expect("staged");
    let staged = std::fs::read_dir(fx.root.join("tools"))
        .expect("tools")
        .flatten()
        .map(|entry| entry.path())
        .find(|path| path.to_string_lossy().ends_with(".update"))
        .expect("staged file");
    let name = staged.to_string_lossy().into_owned();
    assert!(name.ends_with(&format!(".{}.update", std::process::id())));
    std::fs::write(&staged, "parcial").expect("tamper");
    drop(running);

    assert!(updater.update_if_due().await.is_err());

    assert!(!fx.managed().exists() && !staged.exists());
    assert_eq!(count(&requests, "binary"), 1);
}

#[tokio::test]
async fn a_binary_that_does_not_start_is_not_installed() {
    let fx = Fixture::new("blocked");
    let (url, _) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;

    let outcome = fx.updater_that(&url, |_| false).update_if_due().await;

    assert!(outcome.is_err());
    assert!(!fx.managed().exists());
    assert_eq!(fx.leftovers(), 0);
}

#[tokio::test]
async fn a_download_over_the_limit_or_cut_short_leaves_no_file() {
    let fx = Fixture::new("limit");
    let (url, _) = serve(sums(NEW_BINARY), vec![7u8; 4096]).await;
    let target = fx.root.join("out.bin");
    let client = reqwest::Client::new();
    let asset = format!("{url}/{}", release_asset_name());

    let too_big = download_limited(&client, &asset, &target, 100).await;

    assert!(too_big.is_err());
    assert!(!target.exists());
    let fits = download_limited(&client, &asset, &target, 4096).await;
    assert!(fits.is_ok() && target.exists());
}

#[tokio::test]
async fn only_youtube_downloads_wait_for_the_update() {
    let fx = Fixture::new("providers");
    let (url, requests) = serve(sums(NEW_BINARY), NEW_BINARY.to_vec()).await;
    let updater = fx.updater(&url);

    refresh_before_download(&updater, "https://drive.google.com/file/d/a/view")
        .await
        .expect("drive");
    assert_eq!(count(&requests, "sums"), 0);
    refresh_before_download(&updater, "https://youtu.be/a")
        .await
        .expect("youtube");
    assert_eq!(count(&requests, "sums"), 1);
    assert!(refresh_before_download(&updater, "nada").await.is_err());
}

#[test]
fn checks_that_a_binary_really_starts() {
    let fx = Fixture::new("starts");
    let invalid = fx.root.join("invalid.exe");
    std::fs::write(&invalid, vec![0u8; 4096]).expect("invalid");

    assert!(!runs_on_this_machine(&invalid));
    assert!(runs_on_this_machine(Path::new(env!("CARGO"))));
}

#[test]
fn removes_downloads_left_behind() {
    let fx = Fixture::new("orphans");
    std::fs::create_dir_all(fx.root.join("tools")).expect("tools");
    let orphan = fx.root.join("tools/yt-dlp.999999.update");
    std::fs::write(&orphan, "resto").expect("orphan");
    std::fs::write(fx.managed(), "instalado").expect("managed");

    remove_orphan_downloads(&fx.managed());

    assert!(!orphan.exists() && fx.managed().exists());
}
