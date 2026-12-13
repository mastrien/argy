use std::net::{Ipv4Addr, TcpListener, TcpStream};
use std::path::PathBuf;
use std::sync::Arc;

use crate::library_repository::LibraryDatabase;
use crate::media_domain::{
    AudioOutputFormat, MediaCategory, MediaSourceProvider, NewMediaItemRecord,
};
use crate::sync_commands::SyncService;
use crate::sync_protocol::{SyncChanges, SyncPlaylist, SyncTrackChange};
use crate::sync_server::{start_sync_server, OnApplied, SyncServer};

pub struct Fixture {
    pub root: PathBuf,
    pub db: Arc<LibraryDatabase>,
}

impl Fixture {
    pub fn new(name: &str) -> Self {
        let root = std::env::temp_dir().join(format!("argy_sync_{name}"));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).expect("root");
        let db = LibraryDatabase::open(&root.join("db.sqlite3"), &root).expect("db");
        Self {
            root,
            db: Arc::new(db),
        }
    }

    pub fn add_track(&self, id: &str, has_file: bool) {
        let file = self.root.join(format!("{id}.mp3"));
        if has_file {
            std::fs::write(&file, "audio").expect("audio");
        }
        self.db
            .insert_media_item(NewMediaItemRecord {
                id: id.to_string(),
                title: format!("Faixa {id}"),
                author: "Autor".to_string(),
                source_url: format!("https://youtu.be/{id}"),
                source_provider: MediaSourceProvider::Youtube,
                duration_seconds: 100,
                manual_category: None,
                audio_format: AudioOutputFormat::Mp3,
                bitrate_kbps: 320,
                file_path: file.to_string_lossy().into_owned(),
                cover_art_path: None,
                created_at_epoch_ms: 1,
            })
            .expect("insert");
    }

    pub fn serve(&self) -> (SyncServer, String, String) {
        self.serve_with(Arc::new(|| {}))
    }

    pub fn serve_with(&self, on_applied: OnApplied) -> (SyncServer, String, String) {
        let server = start_sync_server(
            Arc::clone(&self.db),
            ([127, 0, 0, 1], 0).into(),
            self.root.join("covers"),
            on_applied,
        )
        .expect("server");
        let url = format!("http://127.0.0.1:{}", server.port);
        let token = self.db.get_sync_config().expect("config").token;
        (server, url, token)
    }
}

impl Drop for Fixture {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

pub fn change(id: &str, title: &str) -> SyncTrackChange {
    SyncTrackChange {
        id: id.to_string(),
        title: title.to_string(),
        author: "Outro".to_string(),
        category: MediaCategory::Podcast,
        is_category_manual: true,
        playback_start_seconds: 5,
        playback_end_seconds: Some(90),
        last_position_seconds: 42,
    }
}

pub fn playlist(id: &str, track_ids: &[&str]) -> SyncPlaylist {
    SyncPlaylist {
        id: id.to_string(),
        name: "Viagem".to_string(),
        created_at_epoch_ms: 7,
        track_ids: track_ids.iter().map(|id| (*id).to_string()).collect(),
    }
}

#[test]
fn an_invalid_item_rejects_the_whole_batch() {
    let fx = Fixture::new("atomic");
    fx.add_track("a", true);
    let mut bad_range = change("a", "Cortes");
    bad_range.playback_end_seconds = Some(5);
    let batches = [
        vec![change("a", "Válida"), change("a", "  ")],
        vec![change("a", "Válida"), change("a", &"x".repeat(501))],
        vec![change("a", "Válida"), change("", "Sem id")],
        vec![change("a", "Válida"), bad_range],
    ];
    for tracks in batches {
        let changes = SyncChanges {
            tracks,
            ..SyncChanges::default()
        };
        assert!(fx.db.apply_sync_changes(&changes).is_err());
    }
    let repeated = SyncChanges {
        tracks: vec![change("a", "Válida")],
        playlists: vec![playlist("p", &["a", "a"])],
        ..SyncChanges::default()
    };
    let refused = fx.db.apply_sync_changes(&repeated).expect_err("repeated");
    assert_eq!(refused.code(), "INVALID_INPUT");
    assert_eq!(fx.db.get_media_item("a").expect("a").title, "Faixa a");
}

#[test]
fn keeps_one_identity_and_a_secret_token_per_library() {
    let fx = Fixture::new("config");
    let first = fx.db.get_sync_config().expect("config");
    assert!(!first.is_enabled, "o servidor vem desligado");
    assert_eq!(first.token.len(), 64);

    fx.db.reset_sync_token().expect("reset");

    let second = fx.db.get_sync_config().expect("config");
    assert_eq!(second.server_id, first.server_id);
    assert_ne!(second.token, first.token);
    let other = Fixture::new("config_other");
    assert_ne!(
        other.db.get_sync_config().expect("other").token,
        first.token
    );
}

#[test]
fn turns_the_server_on_and_off_and_remembers_the_choice() {
    let fx = Fixture::new("service");
    let service = SyncService::new(
        Arc::clone(&fx.db),
        Ipv4Addr::UNSPECIFIED,
        fx.root.join("covers"),
        Arc::new(|| {}),
    )
    .with_interfaces(|| vec![("Wi-Fi".to_string(), Ipv4Addr::new(192, 168, 0, 2).into())]);
    service.resume().expect("resume");
    assert_eq!(service.status().expect("status").port, None);

    // Porta ocupada: não fica ligado pela metade.
    let busy = TcpListener::bind(("0.0.0.0", 0)).expect("busy");
    let port = busy.local_addr().expect("addr").port();
    fx.db
        .with_connection(|conn| {
            conn.execute("UPDATE sync_server SET port = ?1", [port])?;
            Ok(())
        })
        .expect("port");
    assert!(service.set_enabled(true).is_err());
    assert!(!service.status().expect("status").is_enabled);

    drop(busy);
    let on = service.set_enabled(true).expect("on");
    assert_eq!((on.is_enabled, on.port), (true, Some(port)));
    // O QR aponta para a porta aberta e muda junto com o token.
    let pairing = on.pairing.expect("code");
    assert_eq!(pairing.urls, [format!("http://192.168.0.2:{port}")]);
    let renewed = service.reset_pairing().expect("reset").pairing;
    assert_ne!(renewed.expect("code").qr_svg, pairing.qr_svg);
    let token = fx.db.get_sync_config().expect("config").token;
    service.reset_pairing().expect("reset");
    assert_ne!(fx.db.get_sync_config().expect("config").token, token);
    let off = service.set_enabled(false).expect("off");
    assert_eq!(off.pairing, None);
    assert_eq!((off.is_enabled, off.port), (false, None));
    assert!(
        TcpStream::connect(("127.0.0.1", port)).is_err(),
        "desligado não aceita conexão"
    );
    let again = service.set_enabled(true).expect("again");
    assert_eq!(again.port, Some(port));
    assert!(TcpStream::connect(("127.0.0.1", port)).is_ok());
}

#[test]
fn a_failure_in_the_middle_leaves_nothing_applied() {
    let fx = Fixture::new("rollback");
    fx.add_track("a", true);
    fx.db
        .with_connection(|conn| {
            conn.execute_batch(
                "CREATE TRIGGER falha BEFORE INSERT ON playlists
                 BEGIN SELECT RAISE(ABORT, 'disco cheio'); END;",
            )?;
            Ok(())
        })
        .expect("trigger");
    let changes = SyncChanges {
        tracks: vec![change("a", "Novo")],
        playlists: vec![playlist("p", &["a"])],
        ..SyncChanges::default()
    };

    assert!(fx.db.apply_sync_changes(&changes).is_err());

    assert_eq!(fx.db.get_media_item("a").expect("a").title, "Faixa a");
}

#[test]
fn saving_a_playlist_again_replaces_its_tracks_and_reports_missing_ones() {
    let fx = Fixture::new("replace");
    fx.add_track("a", true);
    fx.add_track("b", true);
    let save = |ids: &[&str]| {
        let changes = SyncChanges {
            playlists: vec![playlist("p", ids)],
            ..SyncChanges::default()
        };
        fx.db.apply_sync_changes(&changes).expect("apply")
    };

    save(&["a", "b"]);
    let report = save(&["b", "nao"]);

    assert_eq!(report.unknown_track_ids, ["nao"]);
    let lists = fx.db.build_sync_snapshot().expect("snapshot").playlists;
    assert_eq!(lists[0].track_ids, ["b"]);
}

#[test]
fn refuses_contradictory_batches() {
    let fx = Fixture::new("contradiction");
    let mut negative = playlist("n", &[]);
    negative.created_at_epoch_ms = -1;
    let batches = [
        SyncChanges {
            playlists: vec![playlist("p", &[]), playlist("p", &[])],
            ..SyncChanges::default()
        },
        SyncChanges {
            playlists: vec![playlist("p", &[])],
            removed_playlist_ids: vec!["p".to_string()],
            ..SyncChanges::default()
        },
        SyncChanges {
            playlists: vec![negative],
            ..SyncChanges::default()
        },
    ];
    for changes in batches {
        let outcome = fx.db.apply_sync_changes(&changes);
        assert_eq!(outcome.expect_err("refused").code(), "INVALID_INPUT");
    }
    assert!(fx.db.list_playlists().expect("list").is_empty());
}
