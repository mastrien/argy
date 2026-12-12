//! Mantém o yt-dlp atualizado numa cópia própria, sem trocar o arquivo de um
//! processo em execução. Falhar aqui nunca impede um download.

use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock};
use std::time::{Duration, Instant};

use tokio::sync::Mutex;

use crate::download_domain::detect_download_source_provider;
use crate::error::{ArgyError, ArgyResult};
use crate::media_domain::MediaSourceProvider;
use crate::quiet_command::quiet_command;
use crate::yt_dlp_release::{
    download_limited, find_sha256_checksum, release_asset_name, sha256_of_file, CHECKSUMS_ASSET,
    MAX_BINARY_BYTES, MAX_CHECKSUMS_BYTES,
};

const CHECK_INTERVAL_MS: i64 = 24 * 60 * 60 * 1000;
const RETRY_AFTER_FAILURE: Duration = Duration::from_secs(15 * 60);
/// Quanto um download de vídeo espera pela atualização antes de seguir.
pub const MAX_UPDATE_WAIT: Duration = Duration::from_secs(45);
pub const LAST_CHECK_FILE: &str = "yt-dlp.last-check";

/// Caminho do yt-dlp que o app executa hoje, se houver algum.
pub type CurrentBinary = dyn Fn() -> Option<PathBuf> + Send + Sync;
pub type Clock = dyn Fn() -> i64 + Send + Sync;
/// Diz se o executável baixado abre nesta máquina.
pub type CanRun = dyn Fn(&Path) -> bool + Send + Sync;

/// O que o atualizador consulta no resto do app; injetável nos testes.
pub struct UpdaterHost {
    pub current_binary: Box<CurrentBinary>,
    pub clock: Box<Clock>,
    pub can_run: Box<CanRun>,
    /// Trava que as execuções do yt-dlp seguram para leitura.
    pub in_use: &'static RwLock<()>,
}

pub fn runs_on_this_machine(binary: &Path) -> bool {
    quiet_command(binary)
        .arg("--version")
        .output()
        .is_ok_and(|output| output.status.success())
}

#[derive(Default)]
struct UpdateState {
    /// Soma do que foi baixado e conferido e espera nenhum yt-dlp rodar.
    staged_hash: Option<String>,
    last_failure: Option<Instant>,
}

pub struct YtDlpUpdater {
    client: reqwest::Client,
    base_url: String,
    managed_path: PathBuf,
    host: UpdaterHost,
    state: Mutex<UpdateState>,
    /// Quando a preparação em curso começou.
    preparing_since: std::sync::Mutex<Option<Instant>>,
}

/// Onde fica a cópia atualizada, dentro da pasta de dados do app.
pub fn managed_yt_dlp_path(app_data_dir: &Path) -> PathBuf {
    let file = if cfg!(windows) {
        "yt-dlp.exe"
    } else {
        "yt-dlp"
    };
    app_data_dir.join("tools").join(file)
}

/// Só HTTPS, inclusive nos redirecionamentos. Sem o cliente restrito não se
/// baixa executável nenhum.
pub fn release_client() -> ArgyResult<reqwest::Client> {
    reqwest::Client::builder()
        .https_only(true)
        // Conexões lentas precisam de folga; o download segue em segundo plano.
        .timeout(Duration::from_secs(600))
        .build()
        .map_err(|err| ArgyError::Internal(format!("Cliente HTTPS indisponível: {err}")))
}

impl YtDlpUpdater {
    pub fn new(
        client: reqwest::Client,
        base_url: &str,
        managed_path: PathBuf,
        host: UpdaterHost,
    ) -> Self {
        Self {
            client,
            base_url: base_url.to_string(),
            managed_path,
            host,
            state: Mutex::default(),
            preparing_since: std::sync::Mutex::default(),
        }
    }

    /// Verifica e atualiza, esperando no máximo `max_wait`; o trabalho continua
    /// em segundo plano se demorar mais.
    pub async fn ensure_current(self: &Arc<Self>, max_wait: Duration) {
        // O prazo conta do início da preparação: uma que travou não atrasa de
        // novo cada download seguinte.
        let waited = self
            .preparing_since
            .lock()
            .ok()
            .and_then(|since| since.map(|at| at.elapsed()));
        let remaining = max_wait.saturating_sub(waited.unwrap_or_default());
        let updater = Arc::clone(self);
        let task = tokio::spawn(async move {
            if let Err(err) = updater.update_if_due().await {
                eprintln!("Atualização do yt-dlp falhou: {err}");
            }
        });
        let _ = tokio::time::timeout(remaining, task).await;
    }

    pub async fn update_if_due(&self) -> ArgyResult<()> {
        let mut state = self.state.lock().await;
        let is_recent_failure = state
            .last_failure
            .is_some_and(|at| at.elapsed() < RETRY_AFTER_FAILURE);
        if is_recent_failure {
            return Ok(());
        }
        self.set_preparing(Some(Instant::now()));
        let result = self.run_update(&mut state).await;
        self.set_preparing(None);
        if result.is_err() {
            state.last_failure = Some(Instant::now());
        }
        result
    }

    async fn run_update(&self, state: &mut UpdateState) -> ArgyResult<()> {
        if state.staged_hash.is_none() {
            if !self.is_check_due() {
                return Ok(());
            }
            state.staged_hash = self.stage_if_outdated().await?;
        }
        let Some(expected) = state.staged_hash.clone() else {
            return Ok(());
        };
        match self.apply_staged(&expected) {
            Ok(false) => Ok(()),
            Ok(true) => {
                state.staged_hash = None;
                self.save_last_check()
            }
            // Sumiu ou mudou: descarta e baixa de novo mais tarde.
            Err(err) => {
                state.staged_hash = None;
                let _ = std::fs::remove_file(self.staged_path());
                Err(err)
            }
        }
    }

    fn set_preparing(&self, since: Option<Instant>) {
        if let Ok(mut current) = self.preparing_since.lock() {
            *current = since;
        }
    }

    fn staged_path(&self) -> PathBuf {
        // Um arquivo por processo: outra instância não escreve por cima.
        self.managed_path
            .with_extension(format!("{}.update", std::process::id()))
    }

    fn last_check_path(&self) -> PathBuf {
        self.managed_path.with_file_name(LAST_CHECK_FILE)
    }

    fn is_check_due(&self) -> bool {
        let checked_at = std::fs::read_to_string(self.last_check_path())
            .ok()
            .and_then(|text| text.trim().parse::<i64>().ok());
        // Um relógio atrasado depois da checagem não pode adiar para sempre.
        checked_at.is_none_or(|at| !(0..CHECK_INTERVAL_MS).contains(&((self.host.clock)() - at)))
    }

    fn save_last_check(&self) -> ArgyResult<()> {
        std::fs::write(self.last_check_path(), (self.host.clock)().to_string())?;
        Ok(())
    }

    /// A soma do binário novo conferido à espera da troca, se houver um.
    async fn stage_if_outdated(&self) -> ArgyResult<Option<String>> {
        if let Some(tools) = self.managed_path.parent() {
            std::fs::create_dir_all(tools)?;
        }
        let expected = self.latest_checksum().await?;
        let current = (self.host.current_binary)();
        if current.is_some_and(|path| sha256_of_file(&path).is_ok_and(|hash| hash == expected)) {
            self.save_last_check()?;
            return Ok(None);
        }
        let staged = self.staged_path();
        let url = format!("{}/{}", self.base_url, release_asset_name());
        download_limited(&self.client, &url, &staged, MAX_BINARY_BYTES).await?;
        if sha256_of_file(&staged)? != expected {
            let _ = std::fs::remove_file(&staged);
            return Err(ArgyError::Internal(
                "O SHA-256 do yt-dlp baixado não confere.".to_string(),
            ));
        }
        Ok(Some(expected))
    }

    async fn latest_checksum(&self) -> ArgyResult<String> {
        let list = self.managed_path.with_file_name(CHECKSUMS_ASSET);
        let url = format!("{}/{CHECKSUMS_ASSET}", self.base_url);
        download_limited(&self.client, &url, &list, MAX_CHECKSUMS_BYTES).await?;
        let sums = std::fs::read_to_string(&list)?;
        let _ = std::fs::remove_file(&list);
        find_sha256_checksum(&sums, release_asset_name()).ok_or_else(|| {
            ArgyError::Internal("A release não publica o SHA-256 do yt-dlp.".to_string())
        })
    }

    /// `false` se há um yt-dlp rodando: a troca fica para a próxima vez.
    fn apply_staged(&self, expected: &str) -> ArgyResult<bool> {
        let Ok(_exclusive) = self.host.in_use.try_write() else {
            return Ok(false);
        };
        let staged = self.staged_path();
        // Conferido de novo: o arquivo pode ter mudado desde o download.
        if sha256_of_file(&staged)? != expected {
            return Err(ArgyError::Internal(
                "O yt-dlp preparado foi alterado no disco.".to_string(),
            ));
        }
        #[cfg(unix)]
        std::fs::set_permissions(&staged, std::os::unix::fs::PermissionsExt::from_mode(0o755))?;
        if !(self.host.can_run)(&staged) {
            return Err(ArgyError::SidecarUnavailable(
                "O yt-dlp baixado não abre nesta máquina.".to_string(),
            ));
        }
        std::fs::rename(staged, &self.managed_path)?;
        Ok(true)
    }
}

/// Antes de um download: só o YouTube usa o yt-dlp.
pub async fn refresh_before_download(updater: &Arc<YtDlpUpdater>, url: &str) -> ArgyResult<()> {
    if detect_download_source_provider(url)? == MediaSourceProvider::Youtube {
        updater.ensure_current(MAX_UPDATE_WAIT).await;
    }
    Ok(())
}

/// Downloads deixados para trás por um app fechado no meio. Só pode rodar
/// quando nenhuma outra instância está aberta.
pub fn remove_orphan_downloads(managed_path: &Path) {
    let Some(tools) = managed_path.parent() else {
        return;
    };
    for entry in std::fs::read_dir(tools).into_iter().flatten().flatten() {
        let path = entry.path();
        if path
            .extension()
            .is_some_and(|extension| extension == "update")
        {
            let _ = std::fs::remove_file(path);
        }
    }
}
