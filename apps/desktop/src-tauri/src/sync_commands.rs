//! Liga e desliga o servidor de sincronização.

use std::net::{IpAddr, Ipv4Addr, SocketAddr};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard};

use serde::Serialize;
use tauri::State;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::sync_pairing::{lan_urls, local_interfaces, pairing_code, PairingCode};
use crate::sync_requests::PeerOverview;
use crate::sync_server::{host_name, start_sync_server, OnApplied, SyncServer};
use crate::sync_upload::settle_interrupted_uploads_if_idle;

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SyncStatus {
    pub is_enabled: bool,
    /// Ausente quando desligado ou quando a porta não pôde ser aberta.
    pub port: Option<u16>,
    /// O QR; ausente sem servidor no ar ou sem rede.
    pub pairing: Option<PairingCode>,
}

pub struct SyncService {
    database: Arc<LibraryDatabase>,
    ip: Ipv4Addr,
    interfaces: fn() -> Vec<(String, IpAddr)>,
    covers_root: PathBuf,
    on_applied: OnApplied,
    server: Mutex<Option<SyncServer>>,
}

impl SyncService {
    pub fn new(
        database: Arc<LibraryDatabase>,
        ip: Ipv4Addr,
        covers_root: PathBuf,
        on_applied: OnApplied,
    ) -> Self {
        Self {
            database,
            ip,
            interfaces: local_interfaces,
            covers_root,
            on_applied,
            server: Mutex::default(),
        }
    }

    #[cfg(test)]
    pub fn with_interfaces(mut self, interfaces: fn() -> Vec<(String, IpAddr)>) -> Self {
        self.interfaces = interfaces;
        self
    }

    fn server(&self) -> ArgyResult<MutexGuard<'_, Option<SyncServer>>> {
        self.server
            .lock()
            .map_err(|_| ArgyError::Internal("Servidor de sincronização indisponível.".into()))
    }

    pub fn status(&self) -> ArgyResult<SyncStatus> {
        let config = self.database.get_sync_config()?;
        let port = self.server()?.as_ref().map(|server| server.port);
        let pairing = match port {
            Some(port) => pairing_code(
                &host_name(),
                lan_urls(&(self.interfaces)(), port),
                &config.token,
            )?,
            None => None,
        };
        Ok(SyncStatus {
            is_enabled: config.is_enabled,
            port,
            pairing,
        })
    }

    /// Token novo, QR novo: o celular pareado precisa ler de novo.
    pub fn reset_pairing(&self) -> ArgyResult<SyncStatus> {
        self.database.reset_sync_token()?;
        self.status()
    }

    /// Sobe o servidor se o usuário o deixou ligado.
    pub fn resume(&self) -> ArgyResult<()> {
        let config = self.database.get_sync_config()?;
        let mut server = self.server()?;
        if config.is_enabled && server.is_none() {
            let address = SocketAddr::from((self.ip, config.port));
            *server = Some(start_sync_server(
                Arc::clone(&self.database),
                address,
                self.covers_root.clone(),
                Arc::clone(&self.on_applied),
            )?);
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
            // Solta o servidor local (se houver) antes de tentar acertar sobras.
            let _ = self.server()?.take();
            settle_interrupted_uploads_if_idle(&self.database, &self.covers_root)?;
        }
        self.status()
    }

    /// Recupera envios presos em `receiving` se nenhuma janela mantém o servidor.
    pub fn peer_overview(&self) -> ArgyResult<PeerOverview> {
        let overview = self.database.peer_overview()?;
        if overview
            .requests
            .iter()
            .any(|request| request.status == "receiving")
            && settle_interrupted_uploads_if_idle(&self.database, &self.covers_root)?
        {
            return self.database.peer_overview();
        }
        Ok(overview)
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
pub fn reset_sync_pairing(service: State<'_, Arc<SyncService>>) -> ArgyResult<SyncStatus> {
    service.reset_pairing()
}

#[tauri::command]
pub fn get_peer_overview(service: State<'_, Arc<SyncService>>) -> ArgyResult<PeerOverview> {
    service.peer_overview()
}

#[tauri::command]
pub fn request_peer_track(
    database: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
) -> ArgyResult<()> {
    database.request_peer_track(&media_id)
}

#[tauri::command]
pub fn forget_peer_request(
    database: State<'_, Arc<LibraryDatabase>>,
    media_id: String,
) -> ArgyResult<()> {
    database.forget_peer_request(&media_id)
}
