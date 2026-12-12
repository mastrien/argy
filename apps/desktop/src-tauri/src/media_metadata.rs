//! Edição de título e autor no arquivo de áudio e na biblioteca.

use std::collections::HashSet;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use crate::error::{ArgyError, ArgyResult};
use crate::library_repository::LibraryDatabase;
use crate::media_domain::{AudioOutputFormat, MediaItem};
use crate::media_padding::{validate_playback_padding, PlaybackPadding};

pub const MAX_METADATA_FIELD_CHARS: usize = 300;

impl LibraryDatabase {
    fn update_media_metadata(
        &self,
        media_id: &str,
        edit: &MediaMetadataEdit,
    ) -> ArgyResult<MediaItem> {
        let seconds = |value: u64| i64::try_from(value).unwrap_or(i64::MAX);
        self.with_connection(|conn| {
            conn.execute(
                "UPDATE media_items
                 SET title = ?1, author = ?2,
                     playback_start_seconds = ?3, playback_end_seconds = ?4
                 WHERE id = ?5",
                rusqlite::params![
                    edit.title,
                    edit.author,
                    seconds(edit.padding.start_seconds),
                    edit.padding.end_seconds.map(seconds),
                    media_id
                ],
            )?;
            Ok(())
        })?;
        self.get_media_item(media_id)
    }
}

/// O que o usuário pode alterar numa mídia salva.
#[derive(Debug, Clone)]
pub struct MediaMetadataEdit {
    pub title: String,
    pub author: String,
    pub padding: PlaybackPadding,
}

/// Faixas sendo regravadas: duas escritas no mesmo temporário o corromperiam.
#[derive(Default)]
pub struct MetadataEditLocks(Mutex<HashSet<String>>);

#[derive(Debug, Clone)]
pub struct AudioTagRewriteSpec {
    pub input_audio_path: PathBuf,
    pub output_audio_path: PathBuf,
    pub title: String,
    pub author: String,
    pub audio_format: AudioOutputFormat,
}

// Quebras de linha e caracteres de controle não cabem numa tag.
fn clean_metadata_field(raw: &str) -> String {
    raw.chars()
        .map(|ch| if ch.is_control() { ' ' } else { ch })
        .collect::<String>()
        .trim()
        .chars()
        .take(MAX_METADATA_FIELD_CHARS)
        .collect()
}

/// Copia áudio e capa sem recodificar, trocando só título e autor.
// Só áudio e capa: capítulos de M4A viram uma faixa de dados que o muxer recusa.
pub fn build_ffmpeg_retag_args(spec: &AudioTagRewriteSpec) -> Vec<String> {
    let input = spec.input_audio_path.to_string_lossy().into_owned();
    let mut args: Vec<String> = [
        "-y",
        "-i",
        &input,
        "-map",
        "0:a",
        "-map",
        "0:v?",
        "-map_metadata",
        "0",
        "-c",
        "copy",
    ]
    .map(String::from)
    .to_vec();
    if spec.audio_format == AudioOutputFormat::Mp3 {
        args.extend(["-id3v2_version".to_string(), "3".to_string()]);
    }
    // No Ogg (OPUS) a tag mora na faixa: só a global deixaria o valor antigo.
    for tag in [
        format!("title={}", spec.title),
        format!("artist={}", spec.author),
    ] {
        for flag in ["-metadata", "-metadata:s:a:0"] {
            args.extend([flag.to_string(), tag.clone()]);
        }
    }
    args.push(spec.output_audio_path.to_string_lossy().into_owned());
    args
}

// Na mesma pasta o `rename` não troca de volume; a extensão informa o formato.
fn retag_temp_path(audio_path: &Path) -> PathBuf {
    let name = audio_path
        .file_name()
        .and_then(|name| name.to_str())
        .unwrap_or("audio");
    audio_path.with_file_name(format!(".argy-retag-{name}"))
}

fn rewrite_file(
    spec: &AudioTagRewriteSpec,
    rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
) -> ArgyResult<()> {
    rewrite(spec)?;
    let size = std::fs::metadata(&spec.output_audio_path).map_or(0, |meta| meta.len());
    if size == 0 {
        return Err(ArgyError::Internal(
            "O ffmpeg não gerou o arquivo com os novos dados.".to_string(),
        ));
    }
    std::fs::rename(&spec.output_audio_path, &spec.input_audio_path)?;
    Ok(())
}

pub fn edit_media_metadata(
    db: &LibraryDatabase,
    locks: &MetadataEditLocks,
    media_id: &str,
    edit: &MediaMetadataEdit,
    rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
) -> ArgyResult<MediaItem> {
    let title = clean_metadata_field(&edit.title);
    if title.is_empty() {
        return Err(ArgyError::InvalidInput(
            "O título não pode ficar vazio.".to_string(),
        ));
    }
    let edit = MediaMetadataEdit {
        title,
        author: clean_metadata_field(&edit.author),
        padding: edit.padding,
    };
    let is_new = locks
        .0
        .lock()
        .map_err(|_| ArgyError::Internal("Trava de edição indisponível.".to_string()))?
        .insert(media_id.to_string());
    if !is_new {
        return Err(ArgyError::InvalidInput(
            "Esta faixa já está sendo editada.".to_string(),
        ));
    }
    let result = apply_edit(db, media_id, edit, rewrite);
    if let Ok(mut editing) = locks.0.lock() {
        editing.remove(media_id);
    }
    result
}

fn apply_edit(
    db: &LibraryDatabase,
    media_id: &str,
    mut edit: MediaMetadataEdit,
    rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
) -> ArgyResult<MediaItem> {
    let item = db.get_media_item(media_id)?;
    // Validado antes de tocar no arquivo: um corte inválido não regrava nada.
    edit.padding = validate_playback_padding(edit.padding, item.duration_seconds)?;
    // Uma entrada sem áudio (só no celular) não tem tags para regravar.
    let is_renamed = item.title != edit.title || item.author != edit.author;
    if is_renamed && !item.file_path.is_empty() {
        rewrite_tags(&item, &edit, rewrite)?;
    }
    // Se o banco falhar aqui, salvar de novo conclui: a escrita é repetível.
    db.update_media_metadata(media_id, &edit)
}

fn rewrite_tags(
    item: &MediaItem,
    edit: &MediaMetadataEdit,
    rewrite: impl FnOnce(&AudioTagRewriteSpec) -> ArgyResult<()>,
) -> ArgyResult<()> {
    let path = PathBuf::from(&item.file_path);
    if !path.is_file() {
        return Err(ArgyError::NotFound(format!(
            "O arquivo de áudio não está mais em {}.",
            item.file_path
        )));
    }
    let spec = AudioTagRewriteSpec {
        output_audio_path: retag_temp_path(&path),
        input_audio_path: path,
        title: edit.title.clone(),
        author: edit.author.clone(),
        audio_format: item.audio_format,
    };
    let rewritten = rewrite_file(&spec, rewrite);
    // A cópia só sobra quando algo falhou; o erro original é o que importa.
    let _ = std::fs::remove_file(&spec.output_audio_path);
    rewritten
}
