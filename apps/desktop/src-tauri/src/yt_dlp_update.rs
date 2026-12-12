//! Mantém o yt-dlp atualizado numa cópia própria, sem trocar o arquivo de um
//! processo em execução. Falhar aqui nunca impede um download.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, Instant};

use tokio::sync::Mutex;

use crate::error::{ArgyError, ArgyResult};
use crate::yt_dlp_release::{
    download_limited, find_sha256_checksum, release_asset_name, sha256_of_file, CHECKSUMS_ASSET,
    MAX_BINARY_BYTES, MAX_CHECKSUMS_BYTES,
};
use crate::yt_dlp_runner::YT_DLP_IN_USE;

const CHECK_INTERVAL_MS: i64 = 24 * 60 * 60 * 1000;
const RETRY_AFTER_FAILURE: Duration = Duration::from_secs(15 * 60);
/// Quanto um download de vídeo espera pela atualização antes de seguir.
pub const MAX_UPDATE_WAIT: Duration = Duration::from_secs(45);
const LAST_CHECK_FILE: &str = "yt-dlp.last-check";

/// Caminho do yt-dlp que o app executa hoje, se houver algum.
pub type CurrentBinary = dyn Fn() -> Option<PathBuf> + Send + Sync;
pub type Clock = dyn Fn() -> i64 + Send + Sync;

#[derive(Default)]
struct UpdateState {
    /// Baixado e conferido, esperando nenhum yt-dlp estar rodando.
    is_staged: bool,
    last_failure: Option<Instant>,
}

pub struct YtDlpUpdater {
    client: reqwest::Client,
    base_url: String,
    managed_path: PathBuf,
    current_binary: Box<CurrentBinary>,
    clock: Box<Clock>,
    state: Mutex<UpdateState>,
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
        .timeout(Duration::from_secs(120))
        .build()
        .map_err(|err| ArgyError::Internal(format!("Cliente HTTPS indisponível: {err}")))
}

impl YtDlpUpdater {
    pub fn new(
        client: reqwest::Client,
        base_url: &str,
        managed_path: PathBuf,
        current_binary: Box<CurrentBinary>,
        clock: Box<Clock>,
    ) -> Self {
        Self {
            client,
            base_url: base_url.to_string(),
            managed_path,
            current_binary,
            clock,
            state: Mutex::default(),
        }
    }

    /// Verifica e atualiza, esperando no máximo `max_wait`; o trabalho continua
    /// em segundo plano se demorar mais.
    pub async fn ensure_current(self: &Arc<Self>, max_wait: Duration) {
        let updater = Arc::clone(self);
        let task = tokio::spawn(async move {
            if let Err(err) = updater.update_if_due().await {
                eprintln!("Atualização do yt-dlp falhou: {err}");
            }
        });
        let _ = tokio::time::timeout(max_wait, task).await;
    }

    pub async fn update_if_due(&self) -> ArgyResult<()> {
        let mut state = self.state.lock().await;
        let is_recent_failure = state
            .last_failure
            .is_some_and(|at| at.elapsed() < RETRY_AFTER_FAILURE);
        if is_recent_failure {
            return Ok(());
        }
        let result = self.run_update(&mut state).await;
        if result.is_err() {
            state.last_failure = Some(Instant::now());
        }
        result
    }

    async fn run_update(&self, state: &mut UpdateState) -> ArgyResult<()> {
        if !state.is_staged {
            if !self.is_check_due() {
                return Ok(());
            }
            state.is_staged = self.stage_if_outdated().await?;
        }
        if state.is_staged && self.apply_staged()? {
            state.is_staged = false;
            self.save_last_check()?;
        }
        Ok(())
    }

    fn staged_path(&self) -> PathBuf {
        self.managed_path.with_extension("update")
    }

    fn last_check_path(&self) -> PathBuf {
        self.managed_path.with_file_name(LAST_CHECK_FILE)
    }

    fn is_check_due(&self) -> bool {
        let checked_at = std::fs::read_to_string(self.last_check_path())
            .ok()
            .and_then(|text| text.trim().parse::<i64>().ok());
        // Um relógio atrasado depois da checagem não pode adiar para sempre.
        checked_at.is_none_or(|at| !(0..CHECK_INTERVAL_MS).contains(&((self.clock)() - at)))
    }

    fn save_last_check(&self) -> ArgyResult<()> {
        std::fs::write(self.last_check_path(), (self.clock)().to_string())?;
        Ok(())
    }

    /// `true` quando há um binário novo conferido à espera da troca.
    async fn stage_if_outdated(&self) -> ArgyResult<bool> {
        if let Some(tools) = self.managed_path.parent() {
            std::fs::create_dir_all(tools)?;
        }
        let expected = self.latest_checksum().await?;
        let current = (self.current_binary)();
        if current.is_some_and(|path| sha256_of_file(&path).is_ok_and(|hash| hash == expected)) {
            self.save_last_check()?;
            return Ok(false);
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
        Ok(true)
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
    fn apply_staged(&self) -> ArgyResult<bool> {
        let Ok(_exclusive) = YT_DLP_IN_USE.try_write() else {
            return Ok(false);
        };
        let staged = self.staged_path();
        #[cfg(unix)]
        std::fs::set_permissions(&staged, std::os::unix::fs::PermissionsExt::from_mode(0o755))?;
        std::fs::rename(staged, &self.managed_path)?;
        Ok(true)
    }
}
