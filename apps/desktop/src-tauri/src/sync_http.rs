//! O mínimo de HTTP/1.1 que a sincronização usa, com limite em tudo o que vem
//! da rede. É escrito aqui porque um servidor genérico (`tiny_http`) alocava o
//! tamanho declarado pelo cliente, mesmo sem token, e derrubava o app.

use std::time::Duration;

use tokio::fs::File;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tokio::time::timeout;

const MAX_HEAD_BYTES: usize = 16 * 1024;
const MAX_DISCARDED_BYTES: usize = 64 * 1024;
const LINGER: Duration = Duration::from_millis(500);
const WRITE_TIMEOUT: Duration = Duration::from_secs(30);
const FILE_CHUNK_BYTES: usize = 64 * 1024;

#[derive(Debug, PartialEq, Eq)]
pub struct RequestHead {
    pub method: String,
    pub path: String,
    pub authorization: Option<String>,
    pub content_length: Option<u64>,
    pub content_type: Option<String>,
}

/// `None` para qualquer coisa fora do que o app envia.
pub fn parse_request_head(text: &str) -> Option<RequestHead> {
    let mut lines = text.split("\r\n");
    let mut request_line = lines.next()?.split(' ');
    let method = request_line.next()?.to_string();
    let target = request_line.next()?;
    if !request_line.next()?.starts_with("HTTP/1.") {
        return None;
    }
    let mut head = RequestHead {
        method,
        path: target.split('?').next()?.to_string(),
        authorization: None,
        content_length: None,
        content_type: None,
    };
    for line in lines.filter(|line| !line.is_empty()) {
        let (name, value) = line.split_once(':')?;
        let value = value.trim();
        if name.eq_ignore_ascii_case("authorization") {
            head.authorization = Some(value.to_string());
        } else if name.eq_ignore_ascii_case("content-type") {
            let mime = value.split(';').next().unwrap_or_default().trim();
            head.content_type = Some(mime.to_ascii_lowercase());
        } else if name.eq_ignore_ascii_case("content-length") {
            if head.content_length.is_some() {
                return None;
            }
            head.content_length = Some(value.parse().ok()?);
        } else if name.eq_ignore_ascii_case("transfer-encoding") {
            return None;
        }
    }
    Some(head)
}

/// Os cabeçalhos e o que já veio do corpo junto com eles.
pub async fn read_head(stream: &mut TcpStream) -> Option<(RequestHead, Vec<u8>)> {
    let mut received = Vec::new();
    let mut chunk = [0u8; 1024];
    loop {
        let read = stream.read(&mut chunk).await.ok()?;
        if read == 0 {
            return None;
        }
        received.extend_from_slice(&chunk[..read]);
        if let Some(end) = received.windows(4).position(|part| part == b"\r\n\r\n") {
            let body_start = received.split_off(end + 4);
            let head = parse_request_head(std::str::from_utf8(&received).ok()?)?;
            return Some((head, body_start));
        }
        if received.len() > MAX_HEAD_BYTES {
            return None;
        }
    }
}

/// `length` já foi conferido contra o limite; a memória cresce com o que chega.
pub async fn read_body(stream: &mut TcpStream, mut body: Vec<u8>, length: u64) -> Option<Vec<u8>> {
    body.truncate(usize::try_from(length).ok()?);
    let missing = length - body.len() as u64;
    stream.take(missing).read_to_end(&mut body).await.ok()?;
    (body.len() as u64 == length).then_some(body)
}

pub async fn write_response(stream: &mut TcpStream, status: u16, body: &str) {
    let response = format!(
        "HTTP/1.1 {status} Argy\r\nContent-Type: application/json; charset=utf-8\r\n\
         Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    // O celular pode ter desistido; não há o que fazer com a falha.
    let _ = timeout(WRITE_TIMEOUT, async {
        stream.write_all(response.as_bytes()).await?;
        stream.shutdown().await
    })
    .await;
    linger(stream).await;
}

/// Manda o arquivo aos pedaços. Se algo falhar no meio, a conexão fecha antes
/// do tamanho prometido e o celular descarta o que chegou.
pub async fn write_file_response(
    stream: &mut TcpStream,
    content_type: &str,
    length: u64,
    file: File,
) {
    let head = format!(
        "HTTP/1.1 200 Argy\r\nContent-Type: {content_type}\r\n\
         Content-Length: {length}\r\nConnection: close\r\n\r\n"
    );
    if write_chunk(stream, head.as_bytes()).await {
        let mut body = file.take(length);
        let mut chunk = vec![0u8; FILE_CHUNK_BYTES];
        loop {
            match body.read(&mut chunk).await {
                Ok(0) | Err(_) => break,
                Ok(read) if !write_chunk(stream, &chunk[..read]).await => break,
                Ok(_) => {}
            }
        }
    }
    let _ = timeout(WRITE_TIMEOUT, stream.shutdown()).await;
    linger(stream).await;
}

/// O prazo vale por pedaço: um arquivo grande demora, um celular parado não.
async fn write_chunk(stream: &mut TcpStream, bytes: &[u8]) -> bool {
    matches!(
        timeout(WRITE_TIMEOUT, stream.write_all(bytes)).await,
        Ok(Ok(()))
    )
}

/// Fechar com bytes por ler faria o cliente perder a resposta. Descarta um
/// pouco, com prazo e sem guardar.
async fn linger(stream: &mut TcpStream) {
    let _ = timeout(LINGER, async {
        let mut chunk = [0u8; 4096];
        let mut discarded = 0;
        while discarded < MAX_DISCARDED_BYTES {
            match stream.read(&mut chunk).await {
                Ok(0) | Err(_) => break,
                Ok(read) => discarded += read,
            }
        }
    })
    .await;
}

#[cfg(test)]
mod tests {
    use super::parse_request_head;

    #[test]
    fn reads_what_the_app_sends_and_refuses_the_rest() {
        let head = parse_request_head(
            "POST /sync/apply?x=1 HTTP/1.1\r\nauthorization: Bearer t\r\nContent-Length: 3\r\n\r\n",
        )
        .expect("head");
        assert_eq!(head.method, "POST");
        assert_eq!(head.path, "/sync/apply");
        assert_eq!(head.authorization.as_deref(), Some("Bearer t"));
        assert_eq!(head.content_length, Some(3));

        for refused in [
            "GET /sync/info\r\n\r\n",
            "GET /sync/info SPDY/3\r\n\r\n",
            "GET / HTTP/1.1\r\nsem-dois-pontos\r\n\r\n",
            "POST / HTTP/1.1\r\nContent-Length: 1\r\nContent-Length: 9\r\n\r\n",
            "POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n",
            "POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n",
        ] {
            assert_eq!(parse_request_head(refused), None, "{refused}");
        }
    }
}
