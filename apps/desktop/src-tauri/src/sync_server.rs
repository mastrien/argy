//! Servidor HTTP da sincronização na rede local (docs/spec-sync.md, seções 2 e 5).

use std::io::Read;
use std::net::SocketAddr;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Arc;
use std::thread::JoinHandle;
use std::time::Duration;

use serde::Serialize;
use tiny_http::{Header, Method, Request, Response, Server};

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sync_protocol::{SyncChanges, SYNC_PROTOCOL_VERSION};

const MAX_BODY_BYTES: u64 = 16 * 1024 * 1024;
const MAX_CONCURRENT_REQUESTS: usize = 8;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ServerInfo {
    server_id: String,
    name: String,
    protocol_version: u32,
}

/// Servidor no ar; ao ser descartado, para de atender e libera a porta.
pub struct SyncServer {
    pub port: u16,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
}

impl Drop for SyncServer {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::SeqCst);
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

pub fn start_sync_server(
    database: Arc<LibraryDatabase>,
    address: SocketAddr,
) -> ArgyResult<SyncServer> {
    let server = Server::http(address).map_err(|err| {
        ArgyError::Network(format!(
            "Não foi possível escutar na porta {}: {err}",
            address.port()
        ))
    })?;
    let port = server
        .server_addr()
        .to_ip()
        .map_or(address.port(), |ip| ip.port());
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = Arc::clone(&stop);
    let thread = std::thread::spawn(move || accept_requests(&server, &database, &stopping));
    Ok(SyncServer {
        port,
        stop,
        thread: Some(thread),
    })
}

fn accept_requests(server: &Server, database: &Arc<LibraryDatabase>, stop: &AtomicBool) {
    let running = Arc::new(AtomicUsize::new(0));
    while !stop.load(Ordering::SeqCst) {
        let Ok(Some(request)) = server.recv_timeout(Duration::from_millis(200)) else {
            continue;
        };
        if running.load(Ordering::SeqCst) >= MAX_CONCURRENT_REQUESTS {
            drop(request);
            continue;
        }
        running.fetch_add(1, Ordering::SeqCst);
        let (database, running) = (Arc::clone(database), Arc::clone(&running));
        // Um cliente lento ocupa a própria thread, não a fila inteira.
        std::thread::spawn(move || {
            answer(&database, request);
            running.fetch_sub(1, Ordering::SeqCst);
        });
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

fn is_authorized(database: &LibraryDatabase, request: &Request) -> ArgyResult<bool> {
    // Lido a cada requisição: trocar o token vale na hora.
    let expected = format!("Bearer {}", database.get_sync_config()?.token);
    Ok(request
        .headers()
        .iter()
        .find(|header| header.field.equiv("Authorization"))
        .is_some_and(|header| is_same_secret(header.value.as_str(), &expected)))
}

fn read_changes(request: &mut Request) -> ArgyResult<SyncChanges> {
    let mut body = Vec::new();
    request
        .as_reader()
        .take(MAX_BODY_BYTES + 1)
        .read_to_end(&mut body)?;
    if body.len() as u64 > MAX_BODY_BYTES {
        return Err(ArgyError::InvalidInput("Envio grande demais.".to_string()));
    }
    serde_json::from_slice(&body)
        .map_err(|err| ArgyError::InvalidInput(format!("Envio inválido: {err}")))
}

fn to_json<T: Serialize>(value: &T) -> ArgyResult<String> {
    serde_json::to_string(value).map_err(|err| ArgyError::Internal(err.to_string()))
}

fn route(database: &LibraryDatabase, request: &mut Request) -> ArgyResult<String> {
    let path = request.url().split('?').next().unwrap_or("").to_string();
    match (request.method(), path.as_str()) {
        (Method::Get, "/sync/info") => to_json(&ServerInfo {
            server_id: database.get_sync_config()?.server_id,
            name: host_name(),
            protocol_version: SYNC_PROTOCOL_VERSION,
        }),
        (Method::Get, "/sync/snapshot") => to_json(&database.build_sync_snapshot()?),
        (Method::Post, "/sync/apply") => {
            let changes = read_changes(request)?;
            to_json(&database.apply_sync_changes(&changes)?)
        }
        _ => Err(ArgyError::NotFound("Rota desconhecida.".to_string())),
    }
}

fn status_of(error: &ArgyError) -> u16 {
    match error {
        ArgyError::InvalidInput(_) => 400,
        ArgyError::NotFound(_) => 404,
        _ => 500,
    }
}

fn answer(database: &LibraryDatabase, mut request: Request) {
    let outcome = match is_authorized(database, &request) {
        Ok(true) => route(database, &mut request).map(|body| (200, body)),
        Ok(false) => Ok((
            401,
            r#"{"error":"Pareamento inválido. Leia o QR de novo."}"#.to_string(),
        )),
        Err(err) => Err(err),
    };
    let (status, body) = outcome.unwrap_or_else(|err| {
        let body = serde_json::json!({ "error": err.to_string() }).to_string();
        (status_of(&err), body)
    });
    let mut response = Response::from_string(body).with_status_code(status);
    if let Ok(header) = Header::from_bytes("Content-Type", "application/json; charset=utf-8") {
        response.add_header(header);
    }
    // O celular pode ter desistido; não há o que fazer com a falha.
    let _ = request.respond(response);
}
