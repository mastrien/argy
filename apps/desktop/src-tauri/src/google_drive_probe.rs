use std::path::Path;

use futures_util::StreamExt;
use tokio::io::AsyncWriteExt;
use url::Url;

use crate::download_domain::{has_video_container_signature, is_video_mime_type};
use crate::error::{ArgyError, ArgyResult};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum GoogleDriveFetchOutcome {
    DownloadedVideo {
        file_name: Option<String>,
        bytes_written: u64,
        confirmed_virus_scan: bool,
    },
    RejectedNonVideo {
        reason: String,
    },
}

fn extract_html_attr(tag: &str, attr: &str) -> Option<String> {
    let lower = tag.to_ascii_lowercase();
    for quote in ['"', '\''] {
        let needle = format!("{attr}={quote}");
        if let Some(start) = lower.find(&needle) {
            let value_start = start + needle.len();
            if let Some(end_rel) = tag[value_start..].find(quote) {
                return Some(tag[value_start..value_start + end_rel].replace("&amp;", "&"));
            }
        }
    }
    None
}

// Google Drive serves an HTML confirmation page for public files >100 MB instead of
// streaming the file directly; parsing the form action + hidden inputs preserves UUID/confirm tokens.
pub fn extract_google_drive_confirmation_url(
    html: &str,
    fallback_base_url: &str,
) -> Option<String> {
    let lower = html.to_ascii_lowercase();
    let form_start = lower.find("<form")?;
    let form_open_end = lower[form_start..].find('>')? + form_start;
    let form_tag = &html[form_start..=form_open_end];
    let action_raw = extract_html_attr(form_tag, "action")?;
    let form_close = lower[form_open_end..]
        .find("</form>")
        .map(|rel| form_open_end + rel)
        .unwrap_or(html.len());
    let form_body = &html[form_open_end..form_close];

    let mut target_url = Url::parse(&action_raw)
        .or_else(|_| Url::parse(fallback_base_url).and_then(|base| base.join(&action_raw)))
        .ok()?;

    let mut cursor = 0;
    while let Some(rel_idx) = form_body[cursor..].to_ascii_lowercase().find("<input") {
        let tag_start = cursor + rel_idx;
        let Some(tag_end_rel) = form_body[tag_start..].find('>') else {
            break;
        };
        let input_tag = &form_body[tag_start..=tag_start + tag_end_rel];
        if let (Some(name), Some(value)) = (
            extract_html_attr(input_tag, "name"),
            extract_html_attr(input_tag, "value"),
        ) {
            target_url.query_pairs_mut().append_pair(&name, &value);
        }
        cursor = tag_start + tag_end_rel + 1;
    }

    Some(target_url.to_string())
}

fn extract_filename_from_disposition(header_value: Option<&str>) -> Option<String> {
    let raw = header_value?;
    for part in raw.split(';') {
        let trimmed = part.trim();
        if let Some(rest) = trimmed.strip_prefix("filename=") {
            return Some(rest.trim_matches('"').trim().to_string());
        }
    }
    None
}

async fn stream_validated_video_response(
    response: reqwest::Response,
    temp_file_path: &Path,
    confirmed_virus_scan: bool,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let status = response.status();
    if !status.is_success() {
        return Ok(GoogleDriveFetchOutcome::RejectedNonVideo {
            reason: format!(
                "Link do Google Drive inacessível ou privado (HTTP {}).",
                status.as_u16()
            ),
        });
    }

    let content_type = response
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("")
        .to_string();
    let disposition_name = extract_filename_from_disposition(
        response
            .headers()
            .get(reqwest::header::CONTENT_DISPOSITION)
            .and_then(|v| v.to_str().ok()),
    );

    let mut stream = response.bytes_stream();
    let mut header_buffer: Vec<u8> = Vec::with_capacity(64);
    while header_buffer.len() < 12 {
        match stream.next().await {
            Some(Ok(chunk)) => header_buffer.extend_from_slice(&chunk),
            Some(Err(err)) => {
                return Err(ArgyError::Internal(format!(
                    "Falha ao ler stream do Drive: {err}"
                )))
            }
            None => break,
        }
    }

    if header_buffer.is_empty() {
        return Ok(GoogleDriveFetchOutcome::RejectedNonVideo {
            reason: "O arquivo do Google Drive está vazio.".to_string(),
        });
    }

    let lower_ct = content_type.to_ascii_lowercase();
    let is_octet = lower_ct.starts_with("application/octet-stream")
        || lower_ct.starts_with("binary/octet-stream");
    let valid_video = is_video_mime_type(&content_type)
        || (is_octet && has_video_container_signature(&header_buffer));

    if !valid_video {
        let reported = if content_type.trim().is_empty() {
            "desconhecido"
        } else {
            content_type.trim()
        };
        return Ok(GoogleDriveFetchOutcome::RejectedNonVideo {
            reason: format!(
                "Download cancelado: o link do Google Drive não é um vídeo (Content-Type: {reported})."
            ),
        });
    }

    if let Some(parent) = temp_file_path.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let mut file = tokio::fs::File::create(temp_file_path).await?;
    file.write_all(&header_buffer).await?;
    let mut bytes_written = u64::try_from(header_buffer.len()).unwrap_or(0);

    while let Some(chunk_res) = stream.next().await {
        let chunk = chunk_res
            .map_err(|err| ArgyError::Internal(format!("Erro durante download do Drive: {err}")))?;
        file.write_all(&chunk).await?;
        bytes_written += u64::try_from(chunk.len()).unwrap_or(0);
    }
    file.flush().await?;

    Ok(GoogleDriveFetchOutcome::DownloadedVideo {
        file_name: disposition_name,
        bytes_written,
        confirmed_virus_scan,
    })
}

pub async fn fetch_validated_google_drive_temp_video(
    client: &reqwest::Client,
    initial_download_url: &str,
    temp_file_path: &Path,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let response = client
        .get(initial_download_url)
        .send()
        .await
        .map_err(|err| ArgyError::Internal(format!("Falha ao consultar Google Drive: {err}")))?;

    if !response.status().is_success() {
        return Ok(GoogleDriveFetchOutcome::RejectedNonVideo {
            reason: format!(
                "Link do Google Drive inacessível ou privado (HTTP {}).",
                response.status().as_u16()
            ),
        });
    }

    let content_type = response
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|v| v.to_str().ok())
        .unwrap_or("")
        .to_ascii_lowercase();

    if content_type.starts_with("text/html") {
        let html = response.text().await.map_err(|err| {
            ArgyError::Internal(format!("Falha ao ler resposta HTML do Drive: {err}"))
        })?;
        let Some(confirm_url) = extract_google_drive_confirmation_url(&html, initial_download_url)
        else {
            return Ok(GoogleDriveFetchOutcome::RejectedNonVideo {
                reason: "O link do Google Drive exige login ou não aponta para um vídeo público."
                    .to_string(),
            });
        };
        let confirmed_resp = client.get(&confirm_url).send().await.map_err(|err| {
            ArgyError::Internal(format!("Falha ao confirmar download no Drive: {err}"))
        })?;
        return stream_validated_video_response(confirmed_resp, temp_file_path, true).await;
    }

    stream_validated_video_response(response, temp_file_path, false).await
}

#[cfg(test)]
mod tests {
    use tokio::io::{AsyncReadExt, AsyncWriteExt};
    use tokio::net::TcpListener;

    use super::{fetch_validated_google_drive_temp_video, GoogleDriveFetchOutcome};

    async fn spawn_mock_drive_server(
        responses: Vec<(&'static str, Vec<u8>)>,
    ) -> (String, tokio::task::JoinHandle<()>) {
        let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
        let addr = listener.local_addr().expect("addr");
        let handle = tokio::spawn(async move {
            for (headers, body) in responses {
                if let Ok((mut socket, _)) = listener.accept().await {
                    let mut buf = [0u8; 2048];
                    let _ = socket.read(&mut buf).await;
                    let head = format!(
                        "HTTP/1.1 200 OK\r\n{headers}Content-Length: {}\r\nConnection: close\r\n\r\n",
                        body.len()
                    );
                    let _ = socket.write_all(head.as_bytes()).await;
                    let _ = socket.write_all(&body).await;
                }
            }
        });
        (format!("http://{addr}"), handle)
    }

    #[tokio::test]
    async fn cancels_immediately_without_writing_temp_file_when_drive_returns_non_video() {
        let (base_url, handle) = spawn_mock_drive_server(vec![(
            "Content-Type: application/pdf\r\n",
            b"%PDF-1.7 fake".to_vec(),
        )])
        .await;
        let temp_path = std::env::temp_dir().join("argy_test_drive_pdf.tmp");
        let _ = std::fs::remove_file(&temp_path);

        let client = reqwest::Client::new();
        let outcome = fetch_validated_google_drive_temp_video(
            &client,
            &format!("{base_url}/uc?id=1"),
            &temp_path,
        )
        .await
        .expect("probe returns outcome");
        handle.abort();

        assert!(matches!(
            outcome,
            GoogleDriveFetchOutcome::RejectedNonVideo { .. }
        ));
        assert!(!temp_path.exists());
    }

    #[tokio::test]
    async fn follows_virus_warning_html_form_and_downloads_mp4() {
        let html = r#"<html><form action="/download" method="get"><input type="hidden" name="id" value="abc"><input type="hidden" name="confirm" value="t"></form></html>"#;
        let mp4_bytes = b"\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00mp42isom".to_vec();
        let (base_url, handle) = spawn_mock_drive_server(vec![
            (
                "Content-Type: text/html; charset=utf-8\r\n",
                html.as_bytes().to_vec(),
            ),
            (
                "Content-Type: video/mp4\r\nContent-Disposition: attachment; filename=\"aula.mp4\"\r\n",
                mp4_bytes,
            ),
        ])
        .await;
        let temp_path = std::env::temp_dir().join("argy_test_drive_video.mp4");
        let _ = std::fs::remove_file(&temp_path);

        let client = reqwest::Client::new();
        let outcome = fetch_validated_google_drive_temp_video(
            &client,
            &format!("{base_url}/uc?id=abc"),
            &temp_path,
        )
        .await
        .expect("download mp4");
        handle.abort();

        assert_eq!(
            outcome,
            GoogleDriveFetchOutcome::DownloadedVideo {
                file_name: Some("aula.mp4".to_string()),
                bytes_written: 24,
                confirmed_virus_scan: true,
            }
        );
        assert!(temp_path.exists());
        let _ = std::fs::remove_file(&temp_path);
    }

    #[tokio::test]
    async fn buffers_small_chunks_before_checking_octet_stream_signature() {
        let listener = TcpListener::bind("127.0.0.1:0").await.expect("bind");
        let addr = listener.local_addr().expect("addr");
        let handle = tokio::spawn(async move {
            if let Ok((mut socket, _)) = listener.accept().await {
                let mut buf = [0u8; 1024];
                let _ = socket.read(&mut buf).await;
                let payload = b"\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00mp42isom";
                let head = format!(
                    "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                    payload.len()
                );
                let _ = socket.write_all(head.as_bytes()).await;
                let _ = socket.write_all(&payload[..4]).await;
                let _ = socket.flush().await;
                tokio::time::sleep(std::time::Duration::from_millis(20)).await;
                let _ = socket.write_all(&payload[4..]).await;
            }
        });
        let temp_path = std::env::temp_dir().join("argy_test_drive_chunked.mp4");
        let _ = std::fs::remove_file(&temp_path);

        let outcome = fetch_validated_google_drive_temp_video(
            &reqwest::Client::new(),
            &format!("http://{addr}/uc?id=chunked"),
            &temp_path,
        )
        .await
        .expect("download chunked mp4");
        handle.abort();

        assert!(matches!(
            outcome,
            GoogleDriveFetchOutcome::DownloadedVideo {
                bytes_written: 24,
                ..
            }
        ));
        let _ = std::fs::remove_file(&temp_path);
    }
}
