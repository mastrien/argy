//! A release oficial do yt-dlp: nomes dos arquivos, soma publicada e download
//! com limite de tamanho. O que se baixa aqui vira código executado.

use std::path::Path;

use futures_util::StreamExt;
use sha2::{Digest, Sha256};
use tokio::io::AsyncWriteExt;

use crate::error::{ArgyError, ArgyResult};

pub const LATEST_RELEASE_URL: &str = "https://github.com/yt-dlp/yt-dlp/releases/latest/download";
pub const CHECKSUMS_ASSET: &str = "SHA2-256SUMS";
pub const MAX_CHECKSUMS_BYTES: usize = 64 * 1024;
pub const MAX_BINARY_BYTES: usize = 100 * 1024 * 1024;

/// Nome do executável na release para o sistema em que o app roda.
pub fn release_asset_name() -> &'static str {
    if cfg!(windows) {
        "yt-dlp.exe"
    } else if cfg!(target_os = "macos") {
        "yt-dlp_macos"
    } else {
        "yt-dlp_linux"
    }
}

/// SHA-256 de `asset_name` no `SHA2-256SUMS`.
pub fn find_sha256_checksum(sums: &str, asset_name: &str) -> Option<String> {
    sums.lines().find_map(|line| {
        let mut parts = line.split_whitespace();
        let (hash, name) = (parts.next()?, parts.next()?);
        let is_digest = hash.len() == 64 && hash.chars().all(|ch| ch.is_ascii_hexdigit());
        (is_digest && name.trim_start_matches('*') == asset_name).then(|| hash.to_ascii_lowercase())
    })
}

pub fn sha256_of_file(path: &Path) -> ArgyResult<String> {
    let mut hasher = Sha256::new();
    let mut file = std::fs::File::open(path)?;
    let mut buffer = vec![0u8; 64 * 1024];
    loop {
        let read = std::io::Read::read(&mut file, &mut buffer)?;
        if read == 0 {
            break;
        }
        hasher.update(&buffer[..read]);
    }
    Ok(hasher
        .finalize()
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect())
}

fn network(asset: &str, err: impl std::fmt::Display) -> ArgyError {
    ArgyError::Network(format!("Falha ao baixar {asset}: {err}"))
}

/// Grava `url` em `destination`; o parcial é apagado em qualquer falha.
pub async fn download_limited(
    client: &reqwest::Client,
    url: &str,
    destination: &Path,
    max_bytes: usize,
) -> ArgyResult<()> {
    let result = copy_response(client, url, destination, max_bytes).await;
    if result.is_err() {
        let _ = tokio::fs::remove_file(destination).await;
    }
    result
}

async fn copy_response(
    client: &reqwest::Client,
    url: &str,
    destination: &Path,
    max_bytes: usize,
) -> ArgyResult<()> {
    let asset = url.rsplit('/').next().unwrap_or(url);
    let response = client
        .get(url)
        .send()
        .await
        .and_then(reqwest::Response::error_for_status)
        .map_err(|err| network(asset, err))?;
    let mut stream = response.bytes_stream();
    let mut file = tokio::fs::File::create(destination).await?;
    let mut total = 0;
    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|err| network(asset, err))?;
        total += chunk.len();
        if total > max_bytes {
            return Err(network(asset, "o arquivo passou do limite"));
        }
        file.write_all(&chunk).await?;
    }
    // O arquivo pode virar executável: precisa estar inteiro no disco.
    file.flush().await?;
    file.sync_all().await?;
    Ok(())
}
