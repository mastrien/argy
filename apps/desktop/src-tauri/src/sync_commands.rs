//! Liga e desliga o servidor de sincronização.

use std::net::{Ipv4Addr, SocketAddr};
use std::sync::{Arc, Mutex, MutexGuard};

use serde::Serialize;
use tauri::State;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sync_server::{start_sync_server, SyncServer};

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncStatus {
    pub is_enabled: bool,
    /// Ausente quando desligado ou quando a porta não pôde ser aberta.
    pub port: Option<u16>,
}

pub struct SyncService {
    database: Arc<LibraryDatabase>,
    ip: Ipv4Addr,
    server: Mutex<Option<SyncServer>>,
}

impl SyncService {
    pub fn new(database: Arc<LibraryDatabase>, ip: Ipv4Addr) -> Self {
        Self {
            database,
            ip,
            server: Mutex::default(),
        }
    }

    fn server(&self) -> ArgyResult<MutexGuard<'_, Option<SyncServer>>> {
        self.server
            .lock()
            .map_err(|_| ArgyError::Internal("Servidor de sincronização indisponível.".into()))
    }

    pub fn status(&self) -> ArgyResult<SyncStatus> {
        Ok(SyncStatus {
            is_enabled: self.database.get_sync_config()?.is_enabled,
            port: self.server()?.as_ref().map(|server| server.port),
        })
    }

    /// Sobe o servidor se o usuário o deixou ligado.
    pub fn resume(&self) -> ArgyResult<()> {
        let config = self.database.get_sync_config()?;
        let mut server = self.server()?;
        if config.is_enabled && server.is_none() {
            let address = SocketAddr::from((self.ip, config.port));
            *server = Some(start_sync_server(Arc::clone(&self.database), address)?);
        }
        Ok(())
    }

    /// Só fica ligado se a porta abrir.
    pub fn set_enabled(&self, is_enabled: bool) -> ArgyResult<SyncStatus> {
        self.database.set_sync_enabled(is_enabled)?;
        if is_enabled {
            if let Err(err) = self.resume() {
                self.database.set_sync_enabled(false)?;
                return Err(err);
            }
        } else {
            *self.server()? = None;
        }
        self.status()
    }
}

#[tauri::command]
pub fn get_sync_status(service: State<'_, Arc<SyncService>>) -> ArgyResult<SyncStatus> {
    service.status()
}

#[tauri::command]
pub fn set_sync_enabled(
    service: State<'_, Arc<SyncService>>,
    is_enabled: bool,
) -> ArgyResult<SyncStatus> {
    service.set_enabled(is_enabled)
}

#[tauri::command]
pub fn reset_sync_pairing(db: State<'_, Arc<LibraryDatabase>>) -> ArgyResult<()> {
    db.reset_sync_token()
}
