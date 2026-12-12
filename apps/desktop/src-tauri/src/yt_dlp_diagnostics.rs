//! A saída de erro do yt-dlp reduzida ao que cabe no histórico, sem os
//! parâmetros que identificam o computador ou autorizam o acesso à mídia.

const MAX_DIAGNOSTIC_LINES: usize = 20;
const MAX_LINE_CHARS: usize = 300;
/// Caminhos de URL maiores que isto costumam carregar tokens.
const MAX_URL_PATH_CHARS: usize = 25;
const SENSITIVE_KEYS: [&str; 12] = [
    "access_token",
    "visitor_data",
    "ip",
    "sig",
    "signature",
    "lsig",
    "token",
    "key",
    "pot",
    "expire",
    "ei",
    "n",
];
// Falha de DNS fica de fora: sem rede ela também acontece, e largar o IPv4
// voltaria ao caminho lento.
const UNREACHABLE_NETWORK: [&str; 11] = [
    // Windows: os códigos não mudam com o idioma do sistema.
    "[winerror 10049]",
    "[winerror 10051]",
    "[winerror 10065]",
    "network is unreachable",
    "no route to host",
    "cannot assign requested address",
    "address family for hostname not supported",
    "no remote ipv4 addresses",
    "[errno 99]",
    "[errno 101]",
    "[errno 113]",
];

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct YtDlpFailureReport {
    pub summary: String,
    pub details: Vec<String>,
}

fn shorten_urls(line: &str) -> String {
    line.split(' ')
        .map(|word| {
            let Some(scheme) = word.find("://") else {
                return word.to_string();
            };
            let after_scheme = scheme + 3;
            match word[after_scheme..].find('/') {
                Some(slash) if word[after_scheme + slash + 1..].len() >= MAX_URL_PATH_CHARS => {
                    format!("{}/…", &word[..after_scheme + slash])
                }
                _ => word.to_string(),
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn is_value_end(ch: char) -> bool {
    ch.is_whitespace() || matches!(ch, '&' | ';' | '/' | '"' | '\'')
}

/// Troca o valor de `?chave=valor` (ou `/chave/valor`) por reticências.
fn hide_parameters(line: &str) -> String {
    let mut output = String::with_capacity(line.len());
    let mut rest = line;
    while let Some(index) = rest.find(['?', '&', ';', '/']) {
        let (before, after) = rest.split_at(index + 1);
        output.push_str(before);
        rest = after;
        let key_end = after
            .find(|ch: char| !ch.is_ascii_alphabetic() && ch != '_')
            .unwrap_or(after.len());
        let key = after[..key_end].to_ascii_lowercase();
        let separator = after[key_end..].chars().next();
        if !SENSITIVE_KEYS.contains(&key.as_str()) || !matches!(separator, Some('=' | '/')) {
            continue;
        }
        let value = &after[key_end + 1..];
        let value_end = value.find(is_value_end).unwrap_or(value.len());
        if value_end > 0 {
            output.push_str(&after[..=key_end]);
            output.push('…');
            rest = &value[value_end..];
        }
    }
    output.push_str(rest);
    output
}

/// `usuario:senha@host` de um proxy.
fn hide_credentials(line: &str) -> String {
    line.split(' ')
        .map(|word| match (word.find("://"), word.rfind('@')) {
            (Some(scheme), Some(at)) if at > scheme + 3 && word[scheme + 3..at].contains(':') => {
                format!("{}…{}", &word[..scheme + 3], &word[at..])
            }
            _ => word.to_string(),
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn is_ip_address(word: &str) -> bool {
    word.trim_matches(|ch: char| !ch.is_ascii_hexdigit() && ch != ':')
        .parse::<std::net::IpAddr>()
        .is_ok()
}

fn hide_addresses(line: &str) -> String {
    line.split(' ')
        .map(|word| if is_ip_address(word) { "…" } else { word })
        .collect::<Vec<_>>()
        .join(" ")
}

fn redact(line: &str) -> String {
    let redacted = hide_addresses(&hide_parameters(&shorten_urls(&hide_credentials(line))));
    match redacted.char_indices().nth(MAX_LINE_CHARS) {
        Some((cut, _)) => format!("{}…", &redacted[..cut]),
        None => redacted,
    }
}

fn non_blank_lines(output: &str) -> Vec<&str> {
    output
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect()
}

fn last_error_line<'a>(lines: &[&'a str]) -> Option<&'a str> {
    lines
        .iter()
        .rev()
        .find(|line| line.starts_with("ERROR:"))
        .copied()
}

fn is_relevant(line: &str) -> bool {
    [
        "[debug] yt-dlp version",
        "[debug] JS runtimes",
        "WARNING:",
        "ERROR:",
    ]
    .iter()
    .any(|prefix| line.starts_with(prefix))
}

pub fn summarize_yt_dlp_failure(error_output: &str) -> YtDlpFailureReport {
    let lines = non_blank_lines(error_output);
    let summary = last_error_line(&lines)
        .or_else(|| lines.last().copied())
        .unwrap_or("erro sem mensagem");
    let mut details: Vec<String> = lines
        .iter()
        .filter(|line| is_relevant(line))
        .map(|line| redact(line))
        .collect();
    // A primeira (versão) e as últimas, as mais próximas da falha.
    if details.len() > MAX_DIAGNOSTIC_LINES {
        details.drain(1..=details.len() - MAX_DIAGNOSTIC_LINES);
    }
    YtDlpFailureReport {
        summary: redact(summary),
        details,
    }
}

/// Falhas em que insistir só no IPv4 pode ser a própria causa. Só o erro final
/// conta: avisos de tentativas já superadas não explicam a falha.
pub fn is_unreachable_network_failure(error_output: &str) -> bool {
    let lines = non_blank_lines(error_output);
    last_error_line(&lines).is_some_and(|error| {
        let error = error.to_ascii_lowercase();
        UNREACHABLE_NETWORK
            .iter()
            .any(|needle| error.contains(needle))
    })
}

#[cfg(test)]
mod tests {
    use super::{is_unreachable_network_failure, summarize_yt_dlp_failure};

    #[test]
    fn keeps_only_the_relevant_lines_with_the_last_error_as_summary() {
        let report = summarize_yt_dlp_failure(
            "[debug] yt-dlp version 2026.01.01\n[youtube] abc: Downloading\n\n\
             WARNING: lento\nERROR: primeiro\nERROR: vídeo indisponível\n",
        );

        assert_eq!(report.summary, "ERROR: vídeo indisponível");
        assert_eq!(report.details.len(), 4);
        assert!(summarize_yt_dlp_failure("")
            .summary
            .contains("sem mensagem"));
        assert_eq!(
            summarize_yt_dlp_failure("texto solto").summary,
            "texto solto"
        );
    }

    #[test]
    fn hides_tokens_addresses_and_long_media_urls() {
        let report = summarize_yt_dlp_failure(
            "ERROR: https://rr1.googlevideo.com/videoplayback?ip=200.1.2.3&sig=ABCDEF \
             403 em http://a.com/x?token=abc123&v=2 e /ip/200.1.2.3/ fim",
        );

        let summary = report.summary;
        for secret in ["200.1.2.3", "ABCDEF", "abc123"] {
            assert!(!summary.contains(secret), "{secret} em {summary}");
        }
        assert!(summary.contains("https://rr1.googlevideo.com/…"));
        assert!(summary.contains("token=…&v=2"));
        assert!(summary.ends_with("fim"));
    }

    #[test]
    fn limits_the_size_keeping_the_version_and_the_latest_lines() {
        let warnings: String = (0..40).map(|n| format!("WARNING: {n}\n")).collect();
        let report = summarize_yt_dlp_failure(&format!(
            "[debug] yt-dlp version 1\n{warnings}ERROR: {}\n",
            "é".repeat(500)
        ));

        assert_eq!(report.details.len(), 20);
        assert!(report.details[0].contains("version"));
        assert_eq!(report.details[1], "WARNING: 22");
        assert_eq!(report.summary.chars().count(), 301);
    }

    #[test]
    fn redacts_every_history_line_including_credentials_and_bare_addresses() {
        let report = summarize_yt_dlp_failure(
            "WARNING: proxy http://user:s3nha@10.0.0.5:8080 lento\n\
             WARNING: blocked for IP 203.0.113.7, access_token nope\n\
             WARNING: http://a.com/x?access_token=abc&visitor_data=xyz\n\
             ERROR: versão 2026.01.01 às 10:30\n",
        );
        let all = report.details.join("\n");

        for secret in ["s3nha", "203.0.113.7", "=abc", "=xyz"] {
            assert!(!all.contains(secret), "{secret} em {all}");
        }
        assert!(all.contains("http://…@10.0.0.5:8080"));
        assert!(all.contains("2026.01.01 às 10:30"), "{all}");
    }

    #[test]
    fn recognizes_the_windows_socket_errors_in_any_language() {
        for code in ["10049", "10051", "10065"] {
            let line = format!(
                "ERROR: [generic] x: Failed to establish a new connection: [WinError {code}] \
                 Uma operação de soquete foi tentada em uma rede inacessível"
            );
            assert!(is_unreachable_network_failure(&line), "{code}");
        }
    }

    #[test]
    fn only_the_final_error_decides_that_the_network_is_unreachable() {
        assert!(is_unreachable_network_failure(
            "ERROR: <urlopen error [Errno 101] Network is unreachable>"
        ));
        assert!(!is_unreachable_network_failure(
            "WARNING: Network is unreachable\nERROR: vídeo privado"
        ));
        assert!(!is_unreachable_network_failure("ERROR: getaddrinfo failed"));
    }
}
