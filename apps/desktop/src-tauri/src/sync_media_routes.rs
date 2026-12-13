//! As rotas de arquivo: o celular baixa do PC e envia o que o PC pediu.

use std::path::Path;

use tokio::net::TcpStream;

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;
use crate::sync_http::{write_file_response, write_response, RequestHead};
use crate::sync_media::{media_content_type, SyncMediaKind};
use crate::sync_server::{failure, is_authorized, refusal, unpaired, Reply, Shared};
use crate::sync_upload::{
    audio_format_of, cover_extension_of, receive_audio, receive_cover, UploadBody, MAX_COVER_BYTES,
    MAX_UPLOAD_BYTES,
};

pub(crate) async fn send_media(
    database: &LibraryDatabase,
    head: &RequestHead,
    id: &str,
    kind: SyncMediaKind,
    stream: &mut TcpStream,
) {
    match prepare_media(database, head, id, kind, stream).await {
        Ok(None) => {}
        Ok(Some((status, body))) => write_response(stream, status, &body).await,
        Err(err) => {
            let (status, body) = failure(&err);
            write_response(stream, status, &body).await;
        }
    }
}

pub(crate) async fn take_media(
    shared: &Shared,
    head: &RequestHead,
    id: &str,
    kind: SyncMediaKind,
    received: Vec<u8>,
    stream: &mut TcpStream,
) {
    let outcome = accept_media(shared, head, id, kind, received, stream).await;
    let (status, body) = outcome.unwrap_or_else(|err| failure(&err));
    write_response(stream, status, &body).await;
}

/// `None` quando o arquivo já foi enviado.
async fn prepare_media(
    database: &LibraryDatabase,
    head: &RequestHead,
    id: &str,
    kind: SyncMediaKind,
    stream: &mut TcpStream,
) -> ArgyResult<Option<Reply>> {
    if !is_authorized(database, head)? {
        return Ok(Some(unpaired()));
    }
    let missing = || Ok(Some(refusal(404, "O PC não tem este arquivo.")));
    let Some(path) = database.sync_media_file(id, kind)? else {
        return missing();
    };
    let Ok(file) = tokio::fs::File::open(&path).await else {
        return missing();
    };
    let metadata = file.metadata().await?;
    if !metadata.is_file() {
        return missing();
    }
    write_file_response(stream, media_content_type(&path), metadata.len(), file).await;
    Ok(None)
}

/// O áudio e a capa que o PC pediu.
async fn accept_media(
    shared: &Shared,
    head: &RequestHead,
    id: &str,
    kind: SyncMediaKind,
    received: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Reply> {
    let database = &shared.database;
    if !is_authorized(database, head)? {
        return Ok(unpaired());
    }
    let limit = match kind {
        SyncMediaKind::Audio => MAX_UPLOAD_BYTES,
        SyncMediaKind::Cover => MAX_COVER_BYTES,
    };
    let Some(length) = head.content_length.filter(|length| *length > 0) else {
        return Ok(refusal(400, "Falta o tamanho do envio."));
    };
    if length > limit {
        return Ok(refusal(413, "Envio grande demais."));
    }
    let body = UploadBody {
        received,
        length,
        stream,
    };
    let content_type = head.content_type.as_deref().unwrap_or_default();
    let taken = match kind {
        SyncMediaKind::Audio => {
            let Some(format) = audio_format_of(content_type) else {
                return Ok(refusal(415, "Formato de áudio não aceito."));
            };
            let still_paired = || is_authorized(database, head);
            let taken = receive_audio(database, id, format, body, still_paired).await?;
            if taken {
                (shared.on_applied)();
            }
            taken
        }
        SyncMediaKind::Cover => {
            let Some(extension) = cover_extension_of(content_type) else {
                return Ok(refusal(415, "Formato de capa não aceito."));
            };
            let covers: &Path = &shared.covers_root;
            let still_paired = || is_authorized(database, head);
            receive_cover(database, covers, id, extension, body, still_paired).await?
        }
    };
    Ok(if taken {
        (200, "{}".to_string())
    } else {
        refusal(409, "O PC não pediu este arquivo.")
    })
}
