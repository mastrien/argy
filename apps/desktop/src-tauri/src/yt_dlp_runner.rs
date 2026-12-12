//! Execução do yt-dlp: IPv4 forçado, com volta ao padrão quando não há rota.

use std::path::{Path, PathBuf};
use std::sync::RwLock;

use crate::error::{ArgyError, ArgyResult};
use crate::quiet_command::quiet_command;
use crate::yt_dlp_diagnostics::{is_unreachable_network_failure, summarize_yt_dlp_failure};
use crate::yt_dlp_update::LAST_CHECK_FILE;

/// Cada execução lê; a atualização só troca o binário com escrita exclusiva.
pub static YT_DLP_IN_USE: RwLock<()> = RwLock::new(());

// Numa rede com IPv6 que não responde, o yt-dlp espera um endereço por vez.
const FORCE_IPV4: &str = "--force-ipv4";

/// Stdout em caso de sucesso; em caso de falha, a saída de erro completa.
pub type YtDlpAttempt<'a> = dyn Fn(&[String]) -> ArgyResult<Result<String, String>> + 'a;

fn arguments(network: &[&str], args: &[String]) -> Vec<String> {
    ["-v", "--encoding", "utf-8"]
        .iter()
        .chain(network)
        .map(|arg| (*arg).to_string())
        .chain(args.iter().cloned())
        .collect()
}

fn failure(label: &str, stderr: &str, mut earlier: Vec<String>) -> ArgyError {
    let report = summarize_yt_dlp_failure(stderr);
    earlier.extend(report.details);
    ArgyError::ToolFailed {
        message: format!("{label} falhou: {}", report.summary),
        diagnostics: earlier,
    }
}

pub fn run_yt_dlp_with_fallback(
    in_use: &RwLock<()>,
    label: &str,
    args: &[String],
    attempt: &YtDlpAttempt<'_>,
) -> ArgyResult<String> {
    // Uma trava envenenada não impede rodar: ela não protege dado nenhum.
    let _running = in_use
        .read()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    let stderr = match attempt(&arguments(&[FORCE_IPV4], args))? {
        Ok(stdout) => return Ok(stdout),
        Err(stderr) => stderr,
    };
    if !is_unreachable_network_failure(&stderr) {
        return Err(failure(label, &stderr, Vec::new()));
    }
    // A causa da primeira tentativa não pode sumir do histórico.
    let first = format!(
        "Com {FORCE_IPV4}: {}",
        summarize_yt_dlp_failure(&stderr).summary
    );
    attempt(&arguments(&[], args))?.map_err(|stderr| failure(label, &stderr, vec![first]))
}

pub fn run_yt_dlp(bin: &Path, args: &[String], label: &str) -> ArgyResult<String> {
    run_yt_dlp_with_fallback(&YT_DLP_IN_USE, label, args, &|attempt_args| {
        let output = quiet_command(bin)
            .args(attempt_args)
            .output()
            .map_err(|err| {
                ArgyError::SidecarUnavailable(format!("Falha ao executar {label}: {err}"))
            })?;
        Ok(if output.status.success() {
            Ok(String::from_utf8_lossy(&output.stdout).into_owned())
        } else {
            Err(String::from_utf8_lossy(&output.stderr).into_owned())
        })
    })
}

/// A cópia atualizada que não abre (bloqueada) ou que abre e não passa nem do
/// `--version` (corrompida) é descartada, e a embutida assume.
pub fn run_or_discard_managed<T>(
    binary: &Path,
    managed: Option<&Path>,
    run: &dyn Fn(&Path) -> ArgyResult<T>,
    bundled: &dyn Fn() -> ArgyResult<PathBuf>,
    can_run: &dyn Fn(&Path) -> bool,
) -> ArgyResult<T> {
    let is_broken = |err: &ArgyError| match err {
        ArgyError::SidecarUnavailable(_) => true,
        // Um truncado abre e sai com erro: só o `--version` distingue.
        ArgyError::ToolFailed { .. } => !can_run(binary),
        _ => false,
    };
    match run(binary) {
        Err(err) if managed == Some(binary) && is_broken(&err) => {
            eprintln!("yt-dlp atualizado descartado: {err}");
            let _ = std::fs::remove_file(binary);
            let _ = std::fs::remove_file(binary.with_file_name(LAST_CHECK_FILE));
            run(&bundled()?)
        }
        outcome => outcome,
    }
}

#[cfg(test)]
mod tests {
    use std::cell::RefCell;

    use super::run_yt_dlp_with_fallback;
    use crate::error::ArgyError;

    fn run(outcomes: Vec<Result<&str, &str>>) -> (Result<String, ArgyError>, Vec<Vec<String>>) {
        let calls = RefCell::new(Vec::new());
        let pending = RefCell::new(outcomes.into_iter());
        let in_use = std::sync::RwLock::new(());
        let result = run_yt_dlp_with_fallback(&in_use, "yt-dlp", &["URL".to_string()], &|args| {
            assert!(in_use.try_write().is_err(), "a troca precisa esperar");
            calls.borrow_mut().push(args.to_vec());
            let next = pending.borrow_mut().next().expect("chamada esperada");
            Ok(next.map(String::from).map_err(String::from))
        });
        (result, calls.into_inner())
    }

    #[test]
    fn forces_ipv4_with_verbose_output() {
        let (result, calls) = run(vec![Ok("json")]);

        assert_eq!(result.expect("stdout"), "json");
        assert_eq!(
            calls,
            [["-v", "--encoding", "utf-8", "--force-ipv4", "URL"]]
        );
    }

    #[test]
    fn drops_ipv4_only_when_the_network_is_unreachable() {
        let (result, calls) = run(vec![Err("ERROR: Network is unreachable"), Ok("ok")]);
        assert_eq!(result.expect("stdout"), "ok");
        assert_eq!(calls[1], ["-v", "--encoding", "utf-8", "URL"]);

        let (result, calls) = run(vec![Err("ERROR: vídeo privado")]);
        assert_eq!(calls.len(), 1);
        assert!(result
            .expect_err("falha")
            .to_string()
            .contains("vídeo privado"));
    }

    #[test]
    fn keeps_both_causes_when_the_retry_also_fails() {
        let (result, _) = run(vec![
            Err("ERROR: No route to host"),
            Err("WARNING: aviso\nERROR: outra coisa"),
        ]);

        let Err(ArgyError::ToolFailed {
            message,
            diagnostics,
        }) = result
        else {
            panic!("esperava falha de ferramenta");
        };
        assert_eq!(message, "yt-dlp falhou: ERROR: outra coisa");
        assert_eq!(diagnostics[0], "Com --force-ipv4: ERROR: No route to host");
        assert_eq!(diagnostics.len(), 3);
    }

    #[test]
    fn discards_a_broken_managed_copy_and_uses_the_bundled_one() {
        let folder = std::env::temp_dir().join("argy_ytdlp_broken");
        std::fs::create_dir_all(&folder).expect("folder");
        let managed = folder.join("yt-dlp.exe");
        let bundled = || Ok(folder.join("bundled"));
        let unavailable = || ArgyError::SidecarUnavailable("os error 193".into());
        let tool_failed = || ArgyError::ToolFailed {
            message: "PKG corrompido".into(),
            diagnostics: Vec::new(),
        };
        let attempt = |error: &dyn Fn() -> ArgyError, starts: bool, is_managed: bool| {
            std::fs::write(&managed, b"x").expect("managed");
            std::fs::write(folder.join("yt-dlp.last-check"), "1").expect("check");
            let run = |binary: &std::path::Path| {
                if binary == managed {
                    Err(error())
                } else {
                    Ok("embutido")
                }
            };
            let owned = is_managed.then_some(managed.as_path());
            let outcome =
                super::run_or_discard_managed(&managed, owned, &run, &bundled, &|_| starts);
            (outcome.ok(), managed.exists())
        };

        let discarded = (Some("embutido"), false);
        assert_eq!(attempt(&unavailable, true, true), discarded);
        assert_eq!(attempt(&tool_failed, false, true), discarded);
        assert!(!folder.join("yt-dlp.last-check").exists());
        // Um erro comum (vídeo privado) não descarta a cópia que funciona.
        assert_eq!(attempt(&tool_failed, true, true), (None, true));
        assert_eq!(attempt(&unavailable, true, false), (None, true));
        let _ = std::fs::remove_dir_all(folder);
    }
}
