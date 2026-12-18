//! Recebe do celular o áudio e a capa que o PC pediu. Nada é aceito sem um
//! pedido à espera, o nome do arquivo sai do banco e o áudio só entra na
//! entrada quando chega inteiro.

use std::fs::{File as StdFile, OpenOptions, TryLockError};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use tokio::fs::File;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tokio::time::timeout;

use crate::audio_entry::FilledAudio;
use crate::download_orchestrator::sanitize_filename;
use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaItem};

pub const MAX_UPLOAD_BYTES: u64 = 4 * 1024 * 1024 * 1024;
pub const MAX_COVER_BYTES: u64 = 10 * 1024 * 1024;
const CHUNK_TIMEOUT: Duration = Duration::from_secs(30);
const CHUNK_BYTES: usize = 64 * 1024;
const LEFTOVER_PREFIX: &str = ".argy-upload-";
const SYNC_SERVER_LOCK_NAME: &str = "sync-server.lock";
static UPLOAD_SEQUENCE: AtomicU64 = AtomicU64::new(1);

pub fn sync_server_lock_path(covers_root: &Path) -> PathBuf {
    covers_root
        .parent()
        .unwrap_or(covers_root)
        .join(SYNC_SERVER_LOCK_NAME)
}

/// Trava exclusiva do servidor de sincronização: enquanto um servidor estiver
/// no ar (nesta ou em outra janela), outra tentativa recebe `Ok(None)`.
pub fn try_acquire_sync_server_lock(lock_path: &Path) -> ArgyResult<Option<StdFile>> {
    if let Some(parent) = lock_path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    // Sem `.truncate(true)`: no Windows, truncar um arquivo já travado falha.
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(lock_path)?;
    match file.try_lock() {
        Ok(()) => Ok(Some(file)),
        Err(TryLockError::WouldBlock) => Ok(None),
        Err(TryLockError::Error(err)) => Err(err.into()),
    }
}

/// Acerta envios interrompidos apenas quando nenhum servidor está rodando.
pub fn settle_interrupted_uploads_if_idle(
    database: &LibraryDatabase,
    covers_root: &Path,
) -> ArgyResult<bool> {
    let Some(_lock) = try_acquire_sync_server_lock(&sync_server_lock_path(covers_root))? else {
        return Ok(false);
    };
    settle_interrupted_uploads(database, covers_root)?;
    Ok(true)
}

/// Nunca repetido: dois envios não escrevem no mesmo arquivo.
fn temporary_in(directory: &Path, media_id: &str) -> PathBuf {
    let sequence = UPLOAD_SEQUENCE.fetch_add(1, Ordering::Relaxed);
    directory.join(format!("{LEFTOVER_PREFIX}{media_id}-{sequence}"))
}

/// Acerta os envios cortados no meio: o pedido vira falha e o parcial sai do
/// disco. Só pode rodar sem nenhum envio em curso: com o servidor parado, ou na
/// abertura da única janela do app.
pub fn settle_interrupted_uploads(
    database: &LibraryDatabase,
    covers_root: &Path,
) -> ArgyResult<()> {
    database.recover_peer_uploads()?;
    let output = database.get_app_settings()?.output_directory;
    remove_upload_leftovers(Path::new(&output));
    remove_upload_leftovers(covers_root);
    Ok(())
}

fn remove_upload_leftovers(directory: &Path) {
    let Ok(entries) = std::fs::read_dir(directory) else {
        return;
    };
    for entry in entries.filter_map(Result::ok) {
        let name = entry.file_name();
        if name.to_string_lossy().starts_with(LEFTOVER_PREFIX) {
            if let Err(err) = std::fs::remove_file(entry.path()) {
                eprintln!("Envio incompleto não removido: {err}");
            }
        }
    }
}

pub fn audio_format_of(content_type: &str) -> Option<AudioOutputFormat> {
    match content_type {
        "audio/mpeg" => Some(AudioOutputFormat::Mp3),
        "audio/mp4" => Some(AudioOutputFormat::M4a),
        "audio/ogg" => Some(AudioOutputFormat::Opus),
        "audio/flac" => Some(AudioOutputFormat::Flac),
        _ => None,
    }
}

pub fn cover_extension_of(content_type: &str) -> Option<&'static str> {
    match content_type {
        "image/jpeg" => Some("jpg"),
        "image/png" => Some("png"),
        "image/webp" => Some("webp"),
        _ => None,
    }
}

/// O corpo que ainda vem: o que chegou com os cabeçalhos e o resto na conexão.
pub struct UploadBody<'a> {
    pub received: Vec<u8>,
    pub length: u64,
    pub stream: &'a mut TcpStream,
}

impl UploadBody<'_> {
    /// Grava tudo em `path`; `progress` recebe a porcentagem quando ela muda.
    async fn save(
        mut self,
        path: &Path,
        mut progress: impl FnMut(u8) -> ArgyResult<()>,
    ) -> ArgyResult<()> {
        let cut = || ArgyError::Network("O envio do celular não chegou inteiro.".to_string());
        let mut file = File::create(path).await?;
        self.received
            .truncate(usize::try_from(self.length).unwrap_or(usize::MAX));
        file.write_all(&self.received).await?;
        let mut written = self.received.len() as u64;
        let mut chunk = vec![0u8; CHUNK_BYTES];
        let mut reported = 0;
        while written < self.length {
            let wanted = usize::try_from(self.length - written)
                .map_or(CHUNK_BYTES, |left| left.min(CHUNK_BYTES));
            let read = timeout(CHUNK_TIMEOUT, self.stream.read(&mut chunk[..wanted]))
                .await
                .map_err(|_| cut())??;
            if read == 0 {
                return Err(cut());
            }
            file.write_all(&chunk[..read]).await?;
            written += read as u64;
            let percent = u8::try_from(written * 100 / self.length).unwrap_or(100);
            if percent != reported {
                reported = percent;
                progress(percent)?;
            }
        }
        file.flush().await?;
        file.sync_all().await?;
        Ok(())
    }
}

/// Um nome que não sobrescreve nada que já esteja na pasta.
fn free_path(directory: &Path, stem: &str, extension: &str) -> PathBuf {
    let mut path = directory.join(format!("{stem}.{extension}"));
    let mut attempt = 2;
    while path.exists() {
        path = directory.join(format!("{stem}-{attempt}.{extension}"));
        attempt += 1;
    }
    path
}

async fn store_audio(
    database: &LibraryDatabase,
    entry: &MediaItem,
    format: AudioOutputFormat,
    body: UploadBody<'_>,
    still_paired: impl Fn() -> ArgyResult<bool>,
) -> ArgyResult<()> {
    let directory = PathBuf::from(database.get_app_settings()?.output_directory);
    tokio::fs::create_dir_all(&directory).await?;
    let temporary = temporary_in(&directory, &entry.id);
    let saved = body
        .save(&temporary, |percent| {
            database.record_peer_progress(&entry.id, percent)
        })
        .await;
    let filled = saved.and_then(|()| {
        // O token pode ter sido trocado enquanto o arquivo chegava.
        if !still_paired()? {
            return Err(ArgyError::InvalidInput("Pareamento desfeito.".to_string()));
        }
        let stem = format!("{}_{}", sanitize_filename(&entry.title), entry.id);
        fill_entry(database, entry, format, &temporary, &directory, &stem)
    });
    // Depois de renomeado não há mais o que apagar.
    let _ = tokio::fs::remove_file(&temporary).await;
    filled
}

fn fill_entry(
    database: &LibraryDatabase,
    entry: &MediaItem,
    format: AudioOutputFormat,
    temporary: &Path,
    directory: &Path,
    stem: &str,
) -> ArgyResult<()> {
    let path = free_path(directory, stem, format.as_str());
    std::fs::rename(temporary, &path)?;
    let filled = database.fill_empty_entry(
        &entry.id,
        &FilledAudio {
            file_path: path.to_string_lossy().into_owned(),
            cover_art_path: None,
            audio_format: format,
            bitrate_kbps: entry.bitrate_kbps,
            duration_seconds: entry.duration_seconds,
            // Vazio mantém o que o celular já tinha anotado.
            audio_hash: String::new(),
            category: None,
        },
    );
    if !matches!(filled, Ok(true)) {
        let _ = std::fs::remove_file(&path);
    }
    if !filled? {
        return Err(ArgyError::InvalidInput(
            "A faixa já recebeu um áudio por outro caminho.".to_string(),
        ));
    }
    Ok(())
}

/// `false` se o PC não pediu esta faixa. O resultado fica no pedido.
pub async fn receive_audio(
    database: &LibraryDatabase,
    media_id: &str,
    format: AudioOutputFormat,
    body: UploadBody<'_>,
    still_paired: impl Fn() -> ArgyResult<bool>,
) -> ArgyResult<bool> {
    if !database.begin_peer_upload(media_id)? {
        return Ok(false);
    }
    let outcome = match database.get_media_item(media_id) {
        Ok(entry) => store_audio(database, &entry, format, body, still_paired).await,
        Err(err) => Err(err),
    };
    let failure = outcome.as_ref().err().map(ToString::to_string);
    database.finish_peer_upload(media_id, failure.as_deref())?;
    outcome.map(|()| true)
}

/// A capa de uma faixa pedida; chega antes do áudio. `false` se não foi pedida.
pub async fn receive_cover(
    database: &LibraryDatabase,
    covers_root: &Path,
    media_id: &str,
    extension: &str,
    body: UploadBody<'_>,
    still_paired: impl Fn() -> ArgyResult<bool>,
) -> ArgyResult<bool> {
    if !database.is_peer_track_wanted(media_id)? {
        return Ok(false);
    }
    tokio::fs::create_dir_all(covers_root).await?;
    let temporary = temporary_in(covers_root, media_id);
    let saved = body.save(&temporary, |_| Ok(())).await.and_then(|()| {
        if still_paired()? {
            Ok(())
        } else {
            Err(ArgyError::InvalidInput("Pareamento desfeito.".to_string()))
        }
    });
    let path = covers_root.join(format!("{media_id}.{extension}"));
    let stored = match saved {
        Ok(()) => tokio::fs::rename(&temporary, &path)
            .await
            .map_err(ArgyError::from),
        Err(err) => Err(err),
    };
    if let Err(err) = stored {
        let _ = tokio::fs::remove_file(&temporary).await;
        return Err(err);
    }
    database.set_entry_cover(media_id, &path.to_string_lossy())?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::temporary_in;

    #[test]
    fn two_uploads_of_a_track_never_share_a_file() {
        let folder = Path::new("out");

        let first = temporary_in(folder, "a");

        assert_ne!(first, temporary_in(folder, "a"));
    }
}
