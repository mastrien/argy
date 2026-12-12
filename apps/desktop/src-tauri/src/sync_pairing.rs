//! O que o celular lê no QR para encontrar o PC (docs/spec-sync.md, seção 2).

use std::net::{IpAddr, Ipv4Addr};

use qrcode::render::svg;
use qrcode::QrCode;
use serde::Serialize;

use crate::error::{ArgyError, ArgyResult};

const PAIRING_FORMAT_VERSION: u32 = 1;
/// Mais endereços que isso deixariam o QR denso demais para a câmera.
const MAX_ADDRESSES: usize = 4;

#[derive(Serialize)]
struct PairingPayload<'a> {
    argy: u32,
    name: &'a str,
    urls: &'a [String],
    token: &'a str,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PairingCode {
    pub qr_svg: String,
    pub urls: Vec<String>,
}

/// Adaptadores que quase nunca são a rede de casa (WSL, Hyper-V, VPNs…).
fn looks_virtual(interface: &str) -> bool {
    let name = interface.to_lowercase();
    [
        "vethernet",
        "wsl",
        "hyper-v",
        "virtualbox",
        "vmware",
        "docker",
        "vbox",
        "tailscale",
        "zerotier",
        "loopback",
    ]
    .iter()
    .any(|hint| name.contains(hint))
}

/// Só IPv4 de rede privada, a rede física primeiro.
pub fn lan_urls(interfaces: &[(String, IpAddr)], port: u16) -> Vec<String> {
    let mut found: Vec<(bool, Ipv4Addr)> = interfaces
        .iter()
        .filter_map(|(interface, ip)| match ip {
            IpAddr::V4(v4) if v4.is_private() => Some((looks_virtual(interface), *v4)),
            _ => None,
        })
        .collect();
    found.sort();
    let mut urls: Vec<String> = Vec::new();
    for (_, ip) in found {
        let url = format!("http://{ip}:{port}");
        if !urls.contains(&url) {
            urls.push(url);
        }
    }
    urls.truncate(MAX_ADDRESSES);
    urls
}

pub fn local_interfaces() -> Vec<(String, IpAddr)> {
    local_ip_address::list_afinet_netifas().unwrap_or_default()
}

pub fn pairing_payload(name: &str, urls: &[String], token: &str) -> ArgyResult<String> {
    serde_json::to_string(&PairingPayload {
        argy: PAIRING_FORMAT_VERSION,
        name,
        urls,
        token,
    })
    .map_err(|err| ArgyError::Internal(err.to_string()))
}

/// `None` quando o PC não está em rede nenhuma: não há o que o celular alcançar.
pub fn pairing_code(name: &str, urls: Vec<String>, token: &str) -> ArgyResult<Option<PairingCode>> {
    if urls.is_empty() {
        return Ok(None);
    }
    let qr_svg = render_qr(&pairing_payload(name, &urls, token)?)?;
    Ok(Some(PairingCode { qr_svg, urls }))
}

fn render_qr(payload: &str) -> ArgyResult<String> {
    let code = QrCode::new(payload)
        .map_err(|err| ArgyError::Internal(format!("Falha ao gerar o QR: {err}")))?;
    Ok(code
        .render::<svg::Color<'_>>()
        .min_dimensions(256, 256)
        .build())
}

#[cfg(test)]
mod tests {
    use std::net::IpAddr;

    use super::{lan_urls, pairing_code, pairing_payload, render_qr};

    fn interface(name: &str, ip: &str) -> (String, IpAddr) {
        (name.to_string(), ip.parse().expect("ip"))
    }

    #[test]
    fn offers_private_addresses_with_the_physical_network_first() {
        let interfaces = [
            interface("vEthernet (WSL)", "172.20.0.1"),
            interface("Loopback", "127.0.0.1"),
            interface("Wi-Fi", "192.168.0.10"),
            interface("Wi-Fi", "192.168.0.10"),
            interface("Ethernet", "8.8.8.8"),
            interface("Ethernet", "fe80::1"),
            interface("Automático", "169.254.1.1"),
        ];

        let urls = lan_urls(&interfaces, 7420);

        assert_eq!(urls, ["http://192.168.0.10:7420", "http://172.20.0.1:7420"]);
        let many: Vec<_> = (1..9)
            .map(|host| interface("Ethernet", &format!("10.0.0.{host}")))
            .collect();
        assert_eq!(lan_urls(&many, 1).len(), 4);
    }

    #[test]
    fn carries_the_addresses_and_token_in_the_code() {
        let urls = vec!["http://192.168.0.10:7420".to_string()];

        let payload = pairing_payload("PC da \"sala\"", &urls, "segredo").expect("payload");

        let value: serde_json::Value = serde_json::from_str(&payload).expect("json");
        assert_eq!(value["argy"], 1);
        assert_eq!(value["name"], "PC da \"sala\"");
        assert_eq!(value["urls"][0], urls[0]);
        assert_eq!(value["token"], "segredo");
    }

    #[test]
    fn draws_a_different_code_for_each_token_and_none_without_network() {
        let urls = vec!["http://192.168.0.10:7420".to_string()];

        let first = pairing_code("PC", urls.clone(), "a").expect("first");
        let second = pairing_code("PC", urls.clone(), "b").expect("second");

        let first = first.expect("code");
        assert!(first.qr_svg.contains("<svg"));
        // O desenho codifica o conteúdo inteiro, não só o token.
        let payload = pairing_payload("PC", &urls, "a").expect("payload");
        assert_eq!(first.qr_svg, render_qr(&payload).expect("qr"));
        // Nomes que a interface lê.
        let json = serde_json::to_value(&first).expect("json");
        assert!(json.get("qrSvg").is_some() && json.get("urls").is_some());
        assert_eq!(first.urls, urls);
        assert_ne!(first.qr_svg, second.expect("code").qr_svg);
        assert_eq!(pairing_code("PC", Vec::new(), "a").expect("offline"), None);
    }
}
