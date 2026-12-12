use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use crate::error::{ArgyError, ArgyResult};
use crate::google_drive_probe::{
    fetch_validated_google_drive_temp_video, DriveRetryPolicy, GoogleDriveFetchOutcome,
};

const VIDEO: &[u8] = b"\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00mp42isom";
const MEGABYTE: usize = 1024 * 1024;

/// Uma resposta crua por conexão; guarda o que cada pedido enviou.
async fn serve(responses: Vec<Vec<u8>>) -> (String, Arc<Mutex<Vec<String>>>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    let requests = Arc::new(Mutex::new(Vec::new()));
    let seen = Arc::clone(&requests);
    tokio::spawn(async move {
        for response in responses {
            let Ok((mut socket, _)) = listener.accept().await else {
                return;
            };
            let mut buffer = [0u8; 2048];
            let read = socket.read(&mut buffer).await.unwrap_or(0);
            let request = String::from_utf8_lossy(&buffer[..read]).to_ascii_lowercase();
            seen.lock().expect("requests").push(request);
            let _ = socket.write_all(&response).await;
            let _ = socket.shutdown().await;
        }
    });
    (format!("http://{address}/uc?id=abc"), requests)
}

/// `declared` maior que o corpo simula a queda no meio do download.
fn reply(status: &str, headers: &str, declared: usize, body: &[u8]) -> Vec<u8> {
    let head = format!(
        "HTTP/1.1 {status}\r\n{headers}Content-Length: {declared}\r\nConnection: close\r\n\r\n"
    );
    [head.as_bytes(), body].concat()
}

fn video(headers: &str, body: &[u8]) -> Vec<u8> {
    let all = format!("Content-Type: video/mp4\r\n{headers}");
    reply("200 OK", &all, body.len(), body)
}

fn cut_after(body: &[u8], sent: usize) -> Vec<u8> {
    reply(
        "200 OK",
        "Content-Type: video/mp4\r\n",
        body.len(),
        &body[..sent],
    )
}

fn tail(body: &[u8], from: usize) -> Vec<u8> {
    let headers = format!(
        "Content-Type: video/mp4\r\nContent-Range: bytes {from}-{}/{}\r\n",
        body.len() - 1,
        body.len()
    );
    reply(
        "206 Partial Content",
        &headers,
        body.len() - from,
        &body[from..],
    )
}

fn quick_policy() -> DriveRetryPolicy {
    DriveRetryPolicy {
        delays: vec![Duration::ZERO; 2],
        max_attempts: 30,
        stall_limit: Duration::from_secs(5),
    }
}

fn target(name: &str) -> PathBuf {
    let path = std::env::temp_dir().join(format!("argy_drive_{name}.mp4"));
    let _ = std::fs::remove_file(&path);
    path
}

async fn fetch(
    url: &str,
    path: &Path,
    policy: &DriveRetryPolicy,
    retries: &Mutex<Vec<(u32, u64)>>,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let on_retry = |attempt, bytes| retries.lock().expect("retries").push((attempt, bytes));
    let client = reqwest::Client::new();
    fetch_validated_google_drive_temp_video(&client, url, path, policy, &on_retry).await
}

fn file_name_of(outcome: &ArgyResult<GoogleDriveFetchOutcome>) -> Option<String> {
    match outcome {
        Ok(GoogleDriveFetchOutcome::DownloadedVideo { file_name, .. }) => file_name.clone(),
        _ => None,
    }
}

fn downloaded(outcome: ArgyResult<GoogleDriveFetchOutcome>) -> (u64, bool) {
    match outcome.expect("download") {
        GoogleDriveFetchOutcome::DownloadedVideo {
            bytes_written,
            confirmed_virus_scan,
            ..
        } => (bytes_written, confirmed_virus_scan),
        other => panic!("esperava vídeo, veio {other:?}"),
    }
}

#[tokio::test]
async fn cancels_immediately_without_writing_temp_file_when_drive_returns_non_video() {
    let body = b"%PDF-1.7 fake";
    let response = reply(
        "200 OK",
        "Content-Type: application/pdf\r\n",
        body.len(),
        body,
    );
    let (url, _) = serve(vec![response]).await;
    let path = target("pdf");

    let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

    assert!(matches!(
        outcome,
        Ok(GoogleDriveFetchOutcome::RejectedNonVideo { .. })
    ));
    assert!(!path.exists());
}

#[tokio::test]
async fn follows_virus_warning_html_form_and_downloads_mp4() {
    let html = br#"<html><form action="/download" method="get"><input type="hidden" name="id" value="abc"><input type="hidden" name="confirm" value="t"></form></html>"#;
    let page = reply("200 OK", "Content-Type: text/html\r\n", html.len(), html);
    let disposition = "Content-Disposition: attachment; filename=\"aula.mp4\"\r\n";
    let (url, requests) = serve(vec![page, video(disposition, VIDEO)]).await;
    let path = target("confirm");

    let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

    assert_eq!(file_name_of(&outcome).as_deref(), Some("aula.mp4"));
    assert_eq!(downloaded(outcome), (VIDEO.len() as u64, true));
    assert!(requests.lock().expect("requests")[1].contains("confirm=t"));
}

#[tokio::test]
async fn resumes_from_the_bytes_already_on_disk() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let (url, requests) = serve(vec![cut_after(&body, 40), tail(&body, 40)]).await;
    let path = target("resume");
    let retries = Mutex::default();

    let outcome = fetch(&url, &path, &quick_policy(), &retries).await;

    assert_eq!(downloaded(outcome).0, 64);
    assert_eq!(std::fs::read(&path).expect("file"), body);
    assert!(requests.lock().expect("requests")[1].contains("range: bytes=40-"));
    assert_eq!(*retries.lock().expect("retries"), vec![(2, 40)]);
}

#[tokio::test]
async fn starts_over_when_the_range_is_ignored_or_does_not_match() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let ignored = serve(vec![cut_after(&body, 40), video("", &body)]).await;
    let wrong = serve(vec![cut_after(&body, 40), tail(&body, 8), video("", &body)]).await;

    for (name, (url, requests)) in [("ignored", ignored), ("wrong", wrong)] {
        let path = target(name);
        let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

        assert_eq!(downloaded(outcome).0, 64, "{name}");
        assert_eq!(std::fs::read(&path).expect("file"), body, "{name}");
        let last = requests.lock().expect("requests").last().cloned();
        if name == "wrong" {
            assert!(!last.expect("request").contains("range:"), "{name}");
        }
    }
}

#[tokio::test]
async fn a_refusal_after_the_video_was_accepted_is_retried() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let quota = reply("503 Unavailable", "", 0, b"");
    let (url, _) = serve(vec![cut_after(&body, 40), quota, tail(&body, 40)]).await;
    let path = target("quota");

    let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

    assert_eq!(downloaded(outcome).0, 64);
}

#[tokio::test]
async fn gives_up_after_failures_without_progress() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let refusals = vec![reply("503 Unavailable", "", 0, b""); 2];
    let (url, _) = serve([vec![cut_after(&body, 40)], refusals].concat()).await;
    let retries = Mutex::default();

    let outcome = fetch(&url, &target("give_up"), &quick_policy(), &retries).await;

    assert!(matches!(outcome, Err(ArgyError::Network(_))));
    assert_eq!(retries.lock().expect("retries").len(), 2);
}

#[tokio::test]
async fn progress_resets_the_failure_count_but_not_the_total_limit() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(5 * MEGABYTE).collect();
    let step = MEGABYTE + 1;
    let mut responses = vec![cut_after(&body, step)];
    for index in 1..4 {
        let mut partial = tail(&body, index * step);
        partial.truncate(partial.len() - (body.len() - (index + 1) * step));
        responses.push(partial);
    }
    let (url, _) = serve(responses).await;
    let retries = Mutex::default();
    let policy = DriveRetryPolicy {
        max_attempts: 4,
        ..quick_policy()
    };

    let outcome = fetch(&url, &target("progress"), &policy, &retries).await;

    assert!(matches!(outcome, Err(ArgyError::Network(_))));
    let attempts: Vec<u32> = retries
        .lock()
        .expect("retries")
        .iter()
        .map(|r| r.0)
        .collect();
    assert_eq!(attempts, vec![2, 3, 4], "só o teto total encerra");
}

#[tokio::test]
async fn a_stalled_connection_counts_as_a_drop() {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    tokio::spawn(async move {
        let Ok((mut socket, _)) = listener.accept().await else {
            return;
        };
        let _ = socket.write_all(&cut_after(VIDEO, 16)).await;
        tokio::time::sleep(Duration::from_secs(5)).await;
    });
    let policy = DriveRetryPolicy {
        delays: Vec::new(),
        max_attempts: 1,
        stall_limit: Duration::from_millis(100),
    };

    let url = format!("http://{address}/uc");
    let outcome = fetch(&url, &target("stall"), &policy, &Mutex::default()).await;

    assert!(matches!(outcome, Err(ArgyError::Network(message)) if message.contains("parado")));
}

#[tokio::test]
async fn buffers_small_chunks_before_checking_octet_stream_signature() {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    tokio::spawn(async move {
        let Ok((mut socket, _)) = listener.accept().await else {
            return;
        };
        let mut buffer = [0u8; 1024];
        let _ = socket.read(&mut buffer).await;
        let headers = "Content-Type: application/octet-stream\r\n";
        let _ = socket
            .write_all(&reply("200 OK", headers, VIDEO.len(), &VIDEO[..4]))
            .await;
        let _ = socket.flush().await;
        tokio::time::sleep(Duration::from_millis(20)).await;
        let _ = socket.write_all(&VIDEO[4..]).await;
    });

    let url = format!("http://{address}/uc");
    let outcome = fetch(&url, &target("chunked"), &quick_policy(), &Mutex::default()).await;

    assert_eq!(downloaded(outcome).0, VIDEO.len() as u64);
}

#[tokio::test]
async fn rejects_an_octet_stream_without_a_video_signature() {
    let body = b"PK\x03\x04 isto nao e um video";
    let headers = "Content-Type: application/octet-stream\r\n";
    let (url, _) = serve(vec![reply("200 OK", headers, body.len(), body)]).await;
    let path = target("zip");

    let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

    assert!(matches!(
        outcome,
        Ok(GoogleDriveFetchOutcome::RejectedNonVideo { .. })
    ));
    assert!(!path.exists());
}

#[tokio::test]
async fn a_stalled_confirmation_page_counts_as_a_drop() {
    let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
    let address = listener.local_addr().expect("address");
    tokio::spawn(async move {
        let Ok((mut socket, _)) = listener.accept().await else {
            return;
        };
        let headers = "Content-Type: text/html\r\n";
        let _ = socket
            .write_all(&reply("200 OK", headers, 500, b"<html><form"))
            .await;
        tokio::time::sleep(Duration::from_secs(5)).await;
    });
    let policy = DriveRetryPolicy {
        delays: Vec::new(),
        max_attempts: 1,
        stall_limit: Duration::from_millis(100),
    };
    let url = format!("http://{address}/uc");
    let retries = Mutex::default();

    let outcome = tokio::time::timeout(
        Duration::from_secs(3),
        fetch(&url, &target("html_stall"), &policy, &retries),
    )
    .await
    .expect("não pode ficar pendurado");

    assert!(matches!(outcome, Err(ArgyError::Network(_))));
}

// Página de cota com HTTP 200 no meio da retomada: não é "não é um vídeo".
#[tokio::test]
async fn a_login_page_after_the_video_was_accepted_is_retried() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let html = b"<html><body>Quota exceeded</body></html>";
    let quota = reply("200 OK", "Content-Type: text/html\r\n", html.len(), html);
    let (url, _) = serve(vec![cut_after(&body, 40), quota, tail(&body, 40)]).await;

    let outcome = fetch(
        &url,
        &target("quota_page"),
        &quick_policy(),
        &Mutex::default(),
    )
    .await;

    assert_eq!(downloaded(outcome).0, 64);
}

#[tokio::test]
async fn never_appends_a_tail_that_does_not_complete_the_original_file() {
    let body: Vec<u8> = VIDEO.iter().copied().cycle().take(64).collect();
    let partial = |content_range: &str, declared: Option<usize>, sent: &[u8]| {
        let length = declared.map_or(String::new(), |n| format!("Content-Length: {n}\r\n"));
        let head = format!(
            "HTTP/1.1 206 Partial Content\r\nContent-Type: video/mp4\r\n\
             Content-Range: {content_range}\r\n{length}Connection: close\r\n\r\n"
        );
        [head.as_bytes(), sent].concat()
    };
    let other_total = partial("bytes 40-69/70", Some(30), &[b'x'; 30]);
    let short = partial("bytes 40-63/64", Some(10), &body[40..50]);
    let too_long = partial("bytes 40-63/64", None, &[b'y'; 40]);
    // Começa antes do pedido e cai no meio: só a checagem do início percebe.
    let start = partial("bytes 8-63/64", Some(56), &body[8..18]);

    let cases = [
        ("total", other_total),
        ("short", short),
        ("long", too_long),
        ("start", start),
    ];
    for (name, bad) in cases {
        let second = if name == "short" {
            tail(&body, 50)
        } else {
            video("", &body)
        };
        let (url, requests) = serve(vec![cut_after(&body, 40), bad, second]).await;
        let path = target(name);

        let outcome = fetch(&url, &path, &quick_policy(), &Mutex::default()).await;

        assert_eq!(downloaded(outcome).0, 64, "{name}");
        assert_eq!(std::fs::read(&path).expect("file"), body, "{name}");
        if name != "short" {
            let last = requests.lock().expect("requests").last().cloned();
            assert!(!last.expect("request").contains("range:"), "{name}");
        }
        let _ = std::fs::remove_file(path);
    }
}
