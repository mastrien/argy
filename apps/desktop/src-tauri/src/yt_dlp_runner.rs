//! Execução do yt-dlp: IPv4 forçado, com volta ao padrão quando não há rota.

use std::path::Path;
use std::sync::RwLock;

use crate::error::{ArgyError, ArgyResult};
use crate::quiet_command::quiet_command;
use crate::yt_dlp_diagnostics::{is_unreachable_network_failure, summarize_yt_dlp_failure};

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
    label: &str,
    args: &[String],
    attempt: &YtDlpAttempt<'_>,
) -> ArgyResult<String> {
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
    // Uma trava envenenada não impede rodar: ela não protege dado nenhum.
    let _running = YT_DLP_IN_USE
        .read()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    run_yt_dlp_with_fallback(label, args, &|attempt_args| {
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

#[cfg(test)]
mod tests {
    use std::cell::RefCell;

    use super::run_yt_dlp_with_fallback;
    use crate::error::ArgyError;

    fn run(outcomes: Vec<Result<&str, &str>>) -> (Result<String, ArgyError>, Vec<Vec<String>>) {
        let calls = RefCell::new(Vec::new());
        let pending = RefCell::new(outcomes.into_iter());
        let result = run_yt_dlp_with_fallback("yt-dlp", &["URL".to_string()], &|args| {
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
}
