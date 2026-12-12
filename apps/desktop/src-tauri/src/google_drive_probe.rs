//! Baixa um vídeo público do Drive, validando antes de gravar e retomando de
//! onde parou quando a rede cai.

use std::path::Path;
use std::time::Duration;

use futures_util::{Stream, StreamExt};
use reqwest::header::{CONTENT_DISPOSITION, CONTENT_RANGE, CONTENT_TYPE, RANGE};
use reqwest::{Response, StatusCode};
use tokio::io::AsyncWriteExt;

use crate::download_domain::{has_video_container_signature, is_video_mime_type};
use crate::drive_confirmation::extract_google_drive_confirmation_url;
use crate::error::{ArgyError, ArgyResult};

/// Avanço que zera a contagem de falhas seguidas.
const MIN_RETRY_PROGRESS_BYTES: u64 = 1024 * 1024;
const SIGNATURE_PROBE_BYTES: usize = 12;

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

#[derive(Debug, Clone)]
pub struct DriveRetryPolicy {
    /// Esperas entre falhas seguidas; acabaram, o download desiste.
    pub delays: Vec<Duration>,
    /// Teto total, para uma rede que cai sempre não prender o job.
    pub max_attempts: u32,
    /// Sem bytes novos por este tempo, a conexão é dada como perdida.
    pub stall_limit: Duration,
}

impl Default for DriveRetryPolicy {
    fn default() -> Self {
        Self {
            delays: [2, 4, 8, 16, 30].map(Duration::from_secs).to_vec(),
            max_attempts: 30,
            stall_limit: Duration::from_secs(60),
        }
    }
}

/// Estado que atravessa as tentativas de um mesmo download.
#[derive(Default)]
struct DriveTransfer {
    /// Só vale para o que este download gravou.
    has_partial: bool,
    has_accepted_video: bool,
    total_bytes: Option<u64>,
    file_name: Option<String>,
    confirmed_virus_scan: bool,
}

struct DriveRequest<'a> {
    client: &'a reqwest::Client,
    url: &'a str,
    target: &'a Path,
    stall_limit: Duration,
}

fn network(context: &str, err: impl std::fmt::Display) -> ArgyError {
    ArgyError::Network(format!("{context}: {err}"))
}

fn header(response: &Response, name: reqwest::header::HeaderName) -> &str {
    response
        .headers()
        .get(name)
        .and_then(|value| value.to_str().ok())
        .unwrap_or("")
}

fn rejected(reason: impl Into<String>) -> GoogleDriveFetchOutcome {
    GoogleDriveFetchOutcome::RejectedNonVideo {
        reason: reason.into(),
    }
}

fn inaccessible(status: StatusCode) -> GoogleDriveFetchOutcome {
    rejected(format!(
        "Link do Google Drive inacessível ou privado (HTTP {}).",
        status.as_u16()
    ))
}

fn file_name_from_disposition(raw: &str) -> Option<String> {
    raw.split(';')
        .find_map(|part| part.trim().strip_prefix("filename="))
        .map(|name| name.trim_matches('"').trim().to_string())
}

/// `bytes início-fim/total` de um trecho que vai até o fim do arquivo.
fn parse_tail_content_range(raw: &str) -> Option<(u64, u64)> {
    let (range, total) = raw.trim().strip_prefix("bytes ")?.split_once('/')?;
    let (start, end) = range.split_once('-')?;
    let (start, end, total): (u64, u64, u64) =
        (start.parse().ok()?, end.parse().ok()?, total.parse().ok()?);
    (start <= end && end.checked_add(1) == Some(total)).then_some((start, total))
}

async fn partial_bytes(transfer: &DriveTransfer, target: &Path) -> u64 {
    if !transfer.has_partial {
        return 0;
    }
    tokio::fs::metadata(target)
        .await
        .map_or(0, |meta| meta.len())
}

async fn next_chunk<S, B>(stream: &mut S, stall_limit: Duration) -> ArgyResult<Option<B>>
where
    S: Stream<Item = reqwest::Result<B>> + Unpin,
{
    match tokio::time::timeout(stall_limit, stream.next()).await {
        Err(_) => Err(network("Download do Drive parado", "sem novos dados")),
        Ok(Some(Err(err))) => Err(network("Erro durante download do Drive", err)),
        Ok(chunk) => Ok(chunk.and_then(Result::ok)),
    }
}

async fn send(request: &DriveRequest<'_>, url: &str, offset: u64) -> ArgyResult<Response> {
    let mut builder = request.client.get(url);
    if offset > 0 {
        builder = builder.header(RANGE, format!("bytes={offset}-"));
    }
    tokio::time::timeout(request.stall_limit, builder.send())
        .await
        .map_err(|_| network("Falha ao consultar Google Drive", "tempo esgotado"))?
        .map_err(|err| network("Falha ao consultar Google Drive", err))
}

fn is_video_response(content_type: &str, head: &[u8]) -> bool {
    let lower = content_type.to_ascii_lowercase();
    let is_octet =
        lower.starts_with("application/octet-stream") || lower.starts_with("binary/octet-stream");
    is_video_mime_type(content_type) || (is_octet && has_video_container_signature(head))
}

async fn write_rest<S, B>(
    mut file: tokio::fs::File,
    stream: &mut S,
    stall_limit: Duration,
) -> ArgyResult<()>
where
    S: Stream<Item = reqwest::Result<B>> + Unpin,
    B: AsRef<[u8]>,
{
    let result = loop {
        match next_chunk(stream, stall_limit).await {
            Ok(Some(chunk)) => file.write_all(chunk.as_ref()).await?,
            Ok(None) => break Ok(()),
            Err(err) => break Err(err),
        }
    };
    // O que chegou antes da queda fica no disco para a retomada.
    file.flush().await?;
    result
}

async fn completed(
    transfer: &mut DriveTransfer,
    target: &Path,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let written = partial_bytes(transfer, target).await;
    if let Some(total) = transfer.total_bytes.filter(|total| *total != written) {
        // Bytes a mais significam um trecho errado: continuar não conserta.
        transfer.has_partial = written < total;
        return Err(network(
            "Download incompleto do Drive",
            format!("{written} de {total} bytes"),
        ));
    }
    Ok(GoogleDriveFetchOutcome::DownloadedVideo {
        file_name: transfer.file_name.clone(),
        bytes_written: written,
        confirmed_virus_scan: transfer.confirmed_virus_scan,
    })
}

/// Resposta completa: só grava depois de confirmar que é vídeo.
async fn store_from_start(
    request: &DriveRequest<'_>,
    response: Response,
    transfer: &mut DriveTransfer,
    confirmed_virus_scan: bool,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    if !response.status().is_success() {
        return Ok(inaccessible(response.status()));
    }
    let content_type = header(&response, CONTENT_TYPE).to_string();
    let file_name = file_name_from_disposition(header(&response, CONTENT_DISPOSITION));
    let total_bytes = response.content_length();
    let mut stream = response.bytes_stream();
    let mut head: Vec<u8> = Vec::with_capacity(64);
    while head.len() < SIGNATURE_PROBE_BYTES {
        match next_chunk(&mut stream, request.stall_limit).await? {
            Some(chunk) => head.extend_from_slice(&chunk),
            None => break,
        }
    }
    if head.is_empty() {
        return Ok(rejected("O arquivo do Google Drive está vazio."));
    }
    if !is_video_response(&content_type, &head) {
        let reported = match content_type.trim() {
            "" => "desconhecido",
            other => other,
        };
        return Ok(rejected(format!(
            "Download cancelado: o link do Google Drive não é um vídeo (Content-Type: {reported})."
        )));
    }
    if let Some(parent) = request.target.parent() {
        tokio::fs::create_dir_all(parent).await?;
    }
    let mut file = tokio::fs::File::create(request.target).await?;
    file.write_all(&head).await?;
    *transfer = DriveTransfer {
        has_partial: true,
        has_accepted_video: true,
        total_bytes,
        file_name,
        confirmed_virus_scan,
    };
    write_rest(file, &mut stream, request.stall_limit).await?;
    completed(transfer, request.target).await
}

/// Resposta a um pedido de trecho: só anexa se continuar exatamente dali.
async fn append_tail(
    request: &DriveRequest<'_>,
    response: Response,
    transfer: &mut DriveTransfer,
    offset: u64,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let status = response.status();
    let range = parse_tail_content_range(header(&response, CONTENT_RANGE));
    let matches = status == StatusCode::PARTIAL_CONTENT
        && range.is_some_and(|(start, total)| {
            start == offset && transfer.total_bytes.is_none_or(|known| known == total)
        });
    if !matches {
        // 206 incompatível ou 416: o parcial não serve mais.
        if status == StatusCode::PARTIAL_CONTENT || status == StatusCode::RANGE_NOT_SATISFIABLE {
            transfer.has_partial = false;
        }
        return Err(network("O Google Drive não retomou o download", status));
    }
    transfer.total_bytes = range.map(|(_, total)| total);
    let file = tokio::fs::OpenOptions::new()
        .append(true)
        .open(request.target)
        .await?;
    let mut stream = response.bytes_stream();
    write_rest(file, &mut stream, request.stall_limit).await?;
    completed(transfer, request.target).await
}

async fn request_video(
    request: &DriveRequest<'_>,
    transfer: &mut DriveTransfer,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let offset = partial_bytes(transfer, request.target).await;
    let mut response = send(request, request.url, offset).await?;
    let mut confirmed = false;
    let is_html = header(&response, CONTENT_TYPE)
        .to_ascii_lowercase()
        .starts_with("text/html");
    if response.status().is_success() && is_html {
        // Também com limite: uma página parada prenderia o download para sempre.
        let html = tokio::time::timeout(request.stall_limit, response.text())
            .await
            .map_err(|_| network("Página de confirmação do Drive parada", "sem novos dados"))?
            .map_err(|err| network("Falha ao ler resposta HTML do Drive", err))?;
        let Some(confirm_url) = extract_google_drive_confirmation_url(&html, request.url) else {
            return Ok(rejected(
                "O link do Google Drive exige login ou não aponta para um vídeo público.",
            ));
        };
        response = send(request, &confirm_url, offset).await?;
        confirmed = true;
    }
    // Um 200 depois de pedir um trecho é o arquivo inteiro: regrava do zero.
    if offset > 0 && response.status() != StatusCode::OK {
        return append_tail(request, response, transfer, offset).await;
    }
    store_from_start(request, response, transfer, confirmed).await
}

// Depois de um vídeo aceito, uma recusa é passageira (cota, erro do servidor)
// e não pode virar "não é um vídeo".
async fn attempt(
    request: &DriveRequest<'_>,
    transfer: &mut DriveTransfer,
) -> ArgyResult<GoogleDriveFetchOutcome> {
    match request_video(request, transfer).await? {
        GoogleDriveFetchOutcome::RejectedNonVideo { reason } if transfer.has_accepted_video => {
            Err(ArgyError::Network(reason))
        }
        outcome => Ok(outcome),
    }
}

/// `on_retry` recebe o número da próxima tentativa e os bytes já no disco.
pub async fn fetch_validated_google_drive_temp_video(
    client: &reqwest::Client,
    initial_download_url: &str,
    temp_file_path: &Path,
    policy: &DriveRetryPolicy,
    on_retry: &(dyn Fn(u32, u64) + Send + Sync),
) -> ArgyResult<GoogleDriveFetchOutcome> {
    let request = DriveRequest {
        client,
        url: initial_download_url,
        target: temp_file_path,
        stall_limit: policy.stall_limit,
    };
    let mut transfer = DriveTransfer::default();
    let mut failures = 0;
    let mut bytes_at_last_reset = 0;
    let mut attempt_number = 1;
    loop {
        let message = match attempt(&request, &mut transfer).await {
            Err(ArgyError::Network(message)) => message,
            other => return other,
        };
        let bytes = partial_bytes(&transfer, temp_file_path).await;
        if bytes.saturating_sub(bytes_at_last_reset) >= MIN_RETRY_PROGRESS_BYTES {
            failures = 0;
            bytes_at_last_reset = bytes;
        }
        let delay = policy.delays.get(failures);
        let Some(delay) = delay.filter(|_| attempt_number < policy.max_attempts) else {
            return Err(ArgyError::Network(message));
        };
        attempt_number += 1;
        on_retry(attempt_number, bytes);
        tokio::time::sleep(*delay).await;
        failures += 1;
    }
}
