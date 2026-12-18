//! Recuperação de envios interrompidos quando outra janela continua aberta.

use std::io::Write;
use std::net::{Ipv4Addr, TcpStream};
use std::sync::Arc;
use std::time::Duration;

use crate::sync_commands::SyncService;
use crate::sync_server::start_sync_server;
use crate::sync_tests::Fixture;

fn empty_library(name: &str) -> Fixture {
    let fx = Fixture::new(name);
    fx.add_track("a", false);
    fx.db
        .with_connection(|conn| {
            conn.execute("UPDATE media_items SET file_path = '' WHERE id = 'a'", [])?;
            Ok(())
        })
        .expect("entry");
    fx
}

fn statuses(fx: &Fixture) -> Vec<(String, String)> {
    fx.db
        .peer_overview()
        .expect("overview")
        .requests
        .into_iter()
        .map(|request| (request.id, request.status))
        .collect()
}

fn hidden_files(fx: &Fixture) -> usize {
    std::fs::read_dir(&fx.root)
        .expect("dir")
        .filter_map(Result::ok)
        .filter(|entry| entry.file_name().to_string_lossy().starts_with('.'))
        .count()
}

fn half_sent(port: u16, token: &str) -> TcpStream {
    let head = format!(
        "PUT /sync/media/a/audio HTTP/1.1\r\nAuthorization: Bearer {token}\r\n\
         Content-Type: audio/mpeg\r\nContent-Length: 8\r\n\r\nmeta"
    );
    let mut stream = TcpStream::connect(("127.0.0.1", port)).expect("connect");
    stream
        .set_read_timeout(Some(Duration::from_secs(15)))
        .expect("timeout");
    stream.write_all(head.as_bytes()).expect("write");
    stream
}

fn wait_until_receiving(fx: &Fixture) {
    for _ in 0..200 {
        if statuses(fx) == [("a".into(), "receiving".into())] && hidden_files(fx) == 1 {
            return;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    panic!("o envio não começou");
}

#[test]
fn second_window_recovers_stuck_receiving_once_server_is_gone() {
    let fx = empty_library("second_window_overview");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let _stream = half_sent(server.port, &token);
    wait_until_receiving(&fx);
    let second_window = SyncService::new(
        Arc::clone(&fx.db),
        Ipv4Addr::LOCALHOST,
        fx.root.join("covers"),
        Arc::new(|| {}),
    );

    // Com o servidor ativo na primeira janela, a segunda não toca no envio.
    let while_running = second_window.peer_overview().expect("overview");
    assert_eq!(while_running.requests[0].status, "receiving");
    assert_eq!(hidden_files(&fx), 1);

    // Quando a primeira janela cai/fecha, a segunda destrava na próxima leitura.
    drop(server);
    let after_drop = second_window.peer_overview().expect("overview after drop");
    assert_eq!(after_drop.requests[0].status, "failed");
    assert!(after_drop.requests[0].message.is_some());
    assert_eq!(hidden_files(&fx), 0);
}

#[test]
fn second_window_disable_and_new_server_recover_orphaned_receiving() {
    let fx = empty_library("second_window_disable");
    let (server, _url, token) = fx.serve();
    fx.db.request_peer_track("a").expect("request");
    let _stream = half_sent(server.port, &token);
    wait_until_receiving(&fx);
    let second_window = SyncService::new(
        Arc::clone(&fx.db),
        Ipv4Addr::LOCALHOST,
        fx.root.join("covers"),
        Arc::new(|| {}),
    );

    // Enquanto o primeiro servidor segura a trava, outro não sobe na mesma base.
    assert!(start_sync_server(
        Arc::clone(&fx.db),
        ([127, 0, 0, 1], 0).into(),
        fx.root.join("covers"),
        Arc::new(|| {}),
    )
    .is_err());

    drop(server);
    second_window.set_enabled(false).expect("disable");
    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);
    assert_eq!(hidden_files(&fx), 0);

    // Um servidor novo também acerta qualquer envio preso antes de aceitar pedidos.
    fx.db.request_peer_track("a").expect("request again");
    assert!(fx.db.begin_peer_upload("a").expect("begin"));
    std::fs::write(fx.root.join(".argy-upload-a-99"), b"parcial").expect("leftover");
    let (_restarted, _, _) = fx.serve();
    assert_eq!(statuses(&fx), [("a".into(), "failed".into())]);
    assert_eq!(hidden_files(&fx), 0);
}
