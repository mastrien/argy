//! Os arquivos que o celular baixa do PC: áudio e capa de uma faixa.

use std::path::PathBuf;

use rusqlite::{params, OptionalExtension};

use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncMediaKind {
    Audio,
    Cover,
}

/// Os `id` do Argy só usam estes caracteres, então nada precisa ser decodificado.
fn is_plain_id(id: &str) -> bool {
    !id.is_empty()
        && id
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || "-_.:".contains(ch))
}

/// `/sync/media/{id}/audio` ou `/cover`.
pub fn parse_media_path(path: &str) -> Option<(&str, SyncMediaKind)> {
    let (id, kind) = path.strip_prefix("/sync/media/")?.split_once('/')?;
    let kind = match kind {
        "audio" => SyncMediaKind::Audio,
        "cover" => SyncMediaKind::Cover,
        _ => return None,
    };
    is_plain_id(id).then_some((id, kind))
}

pub fn media_content_type(path: &std::path::Path) -> &'static str {
    let extension = path.extension().and_then(|value| value.to_str());
    match extension.unwrap_or_default().to_ascii_lowercase().as_str() {
        "jpg" | "jpeg" => "image/jpeg",
        "png" => "image/png",
        "webp" => "image/webp",
        _ => "application/octet-stream",
    }
}

impl LibraryDatabase {
    /// O caminho vem do banco, nunca do pedido. `None` se a faixa não existe ou
    /// não tem esse arquivo.
    pub fn sync_media_file(&self, id: &str, kind: SyncMediaKind) -> ArgyResult<Option<PathBuf>> {
        let column = match kind {
            SyncMediaKind::Audio => "file_path",
            SyncMediaKind::Cover => "cover_art_path",
        };
        self.with_connection(|conn| {
            let path: Option<Option<String>> = conn
                .query_row(
                    &format!("SELECT {column} FROM media_items WHERE id = ?1"),
                    params![id],
                    |row| row.get(0),
                )
                .optional()?;
            Ok(path
                .flatten()
                .filter(|path| !path.is_empty())
                .map(PathBuf::from))
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::{media_content_type, parse_media_path, SyncMediaKind};

    #[test]
    fn reads_only_the_two_media_routes_with_a_plain_id() {
        assert_eq!(
            parse_media_path("/sync/media/media-1_a/audio"),
            Some(("media-1_a", SyncMediaKind::Audio))
        );
        assert_eq!(
            parse_media_path("/sync/media/m/cover"),
            Some(("m", SyncMediaKind::Cover))
        );
        for refused in [
            "/sync/media//audio",
            "/sync/media/m",
            "/sync/media/m/outro",
            "/sync/media/a/b/audio",
            "/sync/media/a%2F..%2Fb/audio",
            "/sync/media/a\\b/audio",
            "/sync/snapshot",
        ] {
            assert_eq!(parse_media_path(refused), None, "{refused}");
        }
    }

    #[test]
    fn names_the_cover_type_by_the_extension() {
        for (path, expected) in [
            ("c.JPG", "image/jpeg"),
            ("c.png", "image/png"),
            ("c.webp", "image/webp"),
            ("a.mp3", "application/octet-stream"),
        ] {
            assert_eq!(media_content_type(Path::new(path)), expected, "{path}");
        }
    }
}
