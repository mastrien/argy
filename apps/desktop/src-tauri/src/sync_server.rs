//! Servidor da sincronização na rede local (docs/spec-sync.md, seções 2 e 5).

use std::fs::File as StdFile;
use std::net::SocketAddr;
use std::path::PathBuf;
use std::sync::Arc;
use std::thread::JoinHandle;
use std::time::Duration;

use serde::de::DeserializeOwned;
use serde::Serialize;
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{oneshot, Semaphore};
use tokio::time::timeout;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sync_http::{read_body, read_head, write_response, RequestHead};
use crate::sync_listening::SyncListening;
use crate::sync_media::parse_media_path;
use crate::sync_media_routes::{send_media, take_media};
use crate::sync_protocol::{SyncChanges, SYNC_PROTOCOL_VERSION};
use crate::sync_requests::PhoneReport;
use crate::sync_upload::{
    settle_interrupted_uploads, sync_server_lock_path, try_acquire_sync_server_lock,
};

pub const MAX_BODY_BYTES: u64 = 16 * 1024 * 1024;
pub const MAX_CONNECTIONS: usize = 16;
const HEAD_TIMEOUT: Duration = Duration::from_secs(5);
const BODY_TIMEOUT: Duration = Duration::from_secs(30);

pub(crate) type Reply = (u16, String);

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ServerInfo {
    server_id: String,
    name: String,
    protocol_version: u32,
}

/// Servidor no ar. Ao ser descartado, fecha a porta e as conexões abertas.
pub struct SyncServer {
    pub port: u16,
    shutdown: Option<oneshot::Sender<()>>,
    thread: Option<JoinHandle<()>>,
    // Último campo: só libera a trava depois de `Drop` encerrar a thread.
    _lock: Option<StdFile>,
}

impl Drop for SyncServer {
    fn drop(&mut self) {
        if let Some(shutdown) = self.shutdown.take() {
            let _ = shutdown.send(());
        }
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

pub fn host_name() -> String {
    std::env::var("COMPUTERNAME")
        .or_else(|_| std::env::var("HOSTNAME"))
        .unwrap_or_else(|_| "Argy".to_string())
}

/// Chamado depois de cada mudança vinda do celular.
pub type OnApplied = Arc<dyn Fn() + Send + Sync>;

pub fn start_sync_server(
    database: Arc<LibraryDatabase>,
    address: SocketAddr,
    covers_root: PathBuf,
    on_applied: OnApplied,
) -> ArgyResult<SyncServer> {
    let lock = try_acquire_sync_server_lock(&sync_server_lock_path(&covers_root))?;
    if lock.is_none() {
        return Err(ArgyError::Network(
            "O servidor de sincronização já está em execução em outra janela.".to_string(),
        ));
    }
    settle_interrupted_uploads(&database, &covers_root)?;
    let unavailable = |err: std::io::Error| {
        ArgyError::Network(format!(
            "Não foi possível escutar na porta {}: {err}",
            address.port()
        ))
    };
    let listener = std::net::TcpListener::bind(address).map_err(unavailable)?;
    listener.set_nonblocking(true).map_err(unavailable)?;
    let port = listener.local_addr().map_err(unavailable)?.port();
    // Um runtime próprio: derrubá-lo encerra tudo o que o servidor abriu.
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()?;
    let (shutdown, stopped) = oneshot::channel();
    let shared = Arc::new(Shared {
        database,
        covers_root,
        on_applied,
    });
    let thread = std::thread::spawn(move || {
        runtime.block_on(async {
            tokio::select! {
                _ = stopped => {}
                () = accept_connections(listener, shared) => {}
            }
        });
    });
    Ok(SyncServer {
        port,
        shutdown: Some(shutdown),
        thread: Some(thread),
        _lock: lock,
    })
}

/// O que todas as conexões usam.
pub(crate) struct Shared {
    pub database: Arc<LibraryDatabase>,
    pub covers_root: PathBuf,
    pub on_applied: OnApplied,
}

async fn accept_connections(listener: std::net::TcpListener, shared: Arc<Shared>) {
    let Ok(listener) = TcpListener::from_std(listener) else {
        return;
    };
    let slots = Arc::new(Semaphore::new(MAX_CONNECTIONS));
    loop {
        let Ok((stream, _)) = listener.accept().await else {
            tokio::time::sleep(Duration::from_millis(100)).await;
            continue;
        };
        // Sem vaga, a conexão é fechada na hora.
        let Ok(slot) = Arc::clone(&slots).try_acquire_owned() else {
            continue;
        };
        let shared = Arc::clone(&shared);
        tokio::spawn(async move {
            serve_connection(&shared, stream).await;
            drop(slot);
        });
    }
}

async fn serve_connection(shared: &Shared, mut stream: TcpStream) {
    let database = &shared.database;
    let Ok(Some((head, body_start))) = timeout(HEAD_TIMEOUT, read_head(&mut stream)).await else {
        return;
    };
    if let Some((id, kind)) = parse_media_path(&head.path) {
        match head.method.as_str() {
            "GET" => return send_media(database, &head, id, kind, &mut stream).await,
            "PUT" => return take_media(shared, &head, id, kind, body_start, &mut stream).await,
            _ => {}
        }
    }
    let outcome = respond(database, &head, body_start, &mut stream).await;
    let (status, body) = outcome.unwrap_or_else(|err| failure(&err));
    if status == 200 && head.path == "/sync/apply" {
        (shared.on_applied)();
    }
    write_response(&mut stream, status, &body).await;
}

pub(crate) fn refusal(status: u16, message: &str) -> Reply {
    (status, serde_json::json!({ "error": message }).to_string())
}

pub(crate) fn failure(error: &ArgyError) -> Reply {
    match error {
        ArgyError::InvalidInput(_) => refusal(400, &error.to_string()),
        ArgyError::NotFound(_) => refusal(404, &error.to_string()),
        // Detalhes internos (caminhos, banco) ficam no PC.
        _ => {
            eprintln!("Falha na sincronização: {error}");
            refusal(500, "O PC não conseguiu atender.")
        }
    }
}

/// Compara sem parar na primeira diferença.
fn is_same_secret(left: &str, right: &str) -> bool {
    left.len() == right.len()
        && left
            .bytes()
            .zip(right.bytes())
            .fold(0, |difference, (a, b)| difference | (a ^ b))
            == 0
}

pub(crate) fn is_authorized(database: &LibraryDatabase, head: &RequestHead) -> ArgyResult<bool> {
    // Lido a cada vez: trocar o token vale na hora.
    let expected = format!("Bearer {}", database.get_sync_config()?.token);
    Ok(head
        .authorization
        .as_deref()
        .is_some_and(|given| is_same_secret(given, &expected)))
}

pub(crate) fn unpaired() -> Reply {
    refusal(401, "Pareamento inválido. Leia o QR de novo.")
}

fn to_json<T: Serialize>(value: &T) -> ArgyResult<Reply> {
    serde_json::to_string(value)
        .map(|body| (200, body))
        .map_err(|err| ArgyError::Internal(err.to_string()))
}

async fn respond(
    database: &LibraryDatabase,
    head: &RequestHead,
    body_start: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Reply> {
    if !is_authorized(database, head)? {
        return Ok(unpaired());
    }
    match (head.method.as_str(), head.path.as_str()) {
        ("GET", "/sync/info") => to_json(&ServerInfo {
            server_id: database.get_sync_config()?.server_id,
            name: host_name(),
            protocol_version: SYNC_PROTOCOL_VERSION,
        }),
        ("GET", "/sync/snapshot") => to_json(&database.build_sync_snapshot()?),
        ("POST", "/sync/apply") => apply(database, head, body_start, stream).await,
        ("POST", "/sync/listening") => listening(database, head, body_start, stream).await,
        ("POST", "/sync/requests") => requests(database, head, body_start, stream).await,
        _ => Ok(refusal(404, "Rota desconhecida.")),
    }
}

/// O corpo já conferido, ou a resposta que recusa o envio.
async fn authorized_body(
    database: &LibraryDatabase,
    head: &RequestHead,
    body_start: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Result<Vec<u8>, Reply>> {
    let Some(length) = head.content_length else {
        return Ok(Err(refusal(400, "Falta o tamanho do envio.")));
    };
    if length > MAX_BODY_BYTES {
        return Ok(Err(refusal(413, "Envio grande demais.")));
    }
    let body = timeout(BODY_TIMEOUT, read_body(stream, body_start, length)).await;
    let Ok(Some(body)) = body else {
        return Ok(Err(refusal(400, "O envio não chegou inteiro.")));
    };
    // O token pode ter sido trocado enquanto o corpo chegava.
    if !is_authorized(database, head)? {
        return Ok(Err(unpaired()));
    }
    Ok(Ok(body))
}

fn from_json<T: DeserializeOwned>(body: &[u8]) -> ArgyResult<T> {
    serde_json::from_slice(body)
        .map_err(|err| ArgyError::InvalidInput(format!("Envio inválido: {err}")))
}

async fn apply(
    database: &LibraryDatabase,
    head: &RequestHead,
    body_start: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Reply> {
    match authorized_body(database, head, body_start, stream).await? {
        Ok(body) => {
            let changes: SyncChanges = from_json(&body)?;
            to_json(&database.apply_sync_changes(&changes)?)
        }
        Err(refused) => Ok(refused),
    }
}

async fn listening(
    database: &LibraryDatabase,
    head: &RequestHead,
    body_start: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Reply> {
    match authorized_body(database, head, body_start, stream).await? {
        Ok(body) => {
            let sent: SyncListening = from_json(&body)?;
            to_json(&database.exchange_listening(&sent)?)
        }
        Err(refused) => Ok(refused),
    }
}

async fn requests(
    database: &LibraryDatabase,
    head: &RequestHead,
    body_start: Vec<u8>,
    stream: &mut TcpStream,
) -> ArgyResult<Reply> {
    match authorized_body(database, head, body_start, stream).await? {
        Ok(body) => {
            let report: PhoneReport = from_json(&body)?;
            to_json(&database.exchange_requests(&report)?)
        }
        Err(refused) => Ok(refused),
    }
}
