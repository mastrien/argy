//! Vídeos temporários mantidos após uma falha, para nova tentativa ou exclusão.

use std::fs::File;
use std::path::Path;

use crate::download_domain::{DownloadJobRecord, DownloadJobStage};
use crate::download_source_stage::{now_epoch_ms, AcquiredTempSource};
use crate::error::ArgyResult;
use crate::library_repository::LibraryDatabase;

const MANIFEST_NAME: &str = "retained_source.json";
const INSTANCE_LOCK_NAME: &str = "instance.lock";
pub const RETAINED_VIDEO_NOTE: &str = "O vídeo baixado foi mantido.";
const INTERRUPTED_MESSAGE: &str = "Interrompido: o aplicativo foi fechado durante o processamento.";
const MISSING_VIDEO_MESSAGE: &str =
    "O vídeo temporário não está mais no disco. Adicione o link de novo.";
const UNREADABLE_VIDEO_MESSAGE: &str =
    "Não foi possível ler os dados do vídeo mantido. Use \"Apagar vídeo\" e adicione o link de novo.";

/// Marca, na própria pasta temporária, um vídeo baixado por inteiro.
pub fn remember_retained_source(staging_dir: &Path, source: &AcquiredTempSource) -> ArgyResult<()> {
    let json = serde_json::to_vec(source).map_err(std::io::Error::other)?;
    std::fs::write(staging_dir.join(MANIFEST_NAME), json)?;
    Ok(())
}

/// `None` quando não há marca legível ou o vídeo sumiu do disco.
pub fn recall_retained_source(staging_dir: &Path) -> Option<AcquiredTempSource> {
    let json = std::fs::read(staging_dir.join(MANIFEST_NAME)).ok()?;
    let mut source: AcquiredTempSource = serde_json::from_slice(&json).ok()?;
    source.cover_path = source.cover_path.filter(|path| path.exists());
    has_content(&source.temp_video_path).then_some(source)
}

fn has_content(path: &Path) -> bool {
    std::fs::metadata(path).is_ok_and(|meta| meta.len() > 0)
}

fn has_video_file(job: &DownloadJobRecord) -> bool {
    job.temp_video_path
        .as_deref()
        .is_some_and(|path| has_content(Path::new(path)))
}

pub fn remove_staging(staging_dir: &Path) -> std::io::Result<()> {
    match std::fs::remove_dir_all(staging_dir) {
        Err(err) if err.kind() != std::io::ErrorKind::NotFound => Err(err),
        _ => Ok(()),
    }
}

fn fail_job(db: &LibraryDatabase, job_id: &str, message: &str) -> ArgyResult<()> {
    let now = now_epoch_ms();
    db.mark_download_failed(job_id, message, now)?;
    db.append_download_event(job_id, DownloadJobStage::Failed, message, now)?;
    Ok(())
}

fn confirm_video_deleted(db: &LibraryDatabase, job_id: &str) -> ArgyResult<()> {
    let now = now_epoch_ms();
    db.record_temp_video_deleted(job_id, now)?;
    db.append_download_event(
        job_id,
        DownloadJobStage::CleaningTempVideo,
        "Vídeo temporário apagado do disco com confirmação.",
        now,
    )?;
    Ok(())
}

// Apagar pode falhar (arquivo em uso): o registro diz isso e o job segue.
fn delete_and_record(db: &LibraryDatabase, staging_dir: &Path, job_id: &str) -> ArgyResult<()> {
    match remove_staging(staging_dir) {
        Ok(()) => confirm_video_deleted(db, job_id),
        Err(err) => {
            db.append_download_event(
                job_id,
                DownloadJobStage::CleaningTempVideo,
                &format!("Falha ao apagar o vídeo temporário: {err}"),
                now_epoch_ms(),
            )?;
            Ok(())
        }
    }
}

/// Devolve o job à fila, ou `None` se não há o que repetir.
pub fn reopen_retained_job(
    db: &LibraryDatabase,
    staging_root: &Path,
    job_id: &str,
) -> ArgyResult<Option<DownloadJobRecord>> {
    // A troca de estado é atômica: um segundo clique não duplica o download.
    if !db.claim_retained_job_for_retry(job_id, now_epoch_ms())? {
        return Ok(None);
    }
    // Depois da troca nada pode deixar o job parado na fila sem executor.
    let prepared = prepare_retry(db, &staging_root.join(job_id), job_id);
    if let Err(err) = &prepared {
        fail_job(db, job_id, &err.to_string())?;
    }
    prepared
}

fn prepare_retry(
    db: &LibraryDatabase,
    staging_dir: &Path,
    job_id: &str,
) -> ArgyResult<Option<DownloadJobRecord>> {
    db.append_download_event(
        job_id,
        DownloadJobStage::Queued,
        "Nova tentativa com o vídeo já baixado.",
        now_epoch_ms(),
    )?;
    let job = db.get_download_job(job_id)?;
    if complete_if_indexed(db, staging_dir, &job)? {
        return Ok(None);
    }
    if recall_retained_source(staging_dir).is_some() {
        return Ok(Some(job));
    }
    // Sem os dados mas com o vídeo no disco, quem decide apagar é o usuário.
    if has_video_file(&job) {
        fail_job(db, job_id, UNREADABLE_VIDEO_MESSAGE)?;
    } else {
        delete_and_record(db, staging_dir, job_id)?;
        fail_job(db, job_id, MISSING_VIDEO_MESSAGE)?;
    }
    Ok(None)
}

pub fn discard_retained_video(
    db: &LibraryDatabase,
    staging_root: &Path,
    job_id: &str,
) -> ArgyResult<()> {
    if !db.claim_retained_video_for_discard(job_id, now_epoch_ms())? {
        return Ok(());
    }
    if let Err(err) = remove_staging(&staging_root.join(job_id)) {
        db.release_retained_video(job_id, now_epoch_ms())?;
        return Err(err.into());
    }
    confirm_video_deleted(db, job_id)
}

/// Toda instância mantém a trava compartilhada enquanto vive; só quem a
/// consegue exclusiva (nenhuma outra aberta) executa `settle`.
pub fn hold_instance_lock(app_data_dir: &Path, settle: impl FnOnce()) -> ArgyResult<File> {
    std::fs::create_dir_all(app_data_dir)?;
    let file = File::create(app_data_dir.join(INSTANCE_LOCK_NAME))?;
    if file.try_lock().is_ok() {
        settle();
        file.unlock()?;
    }
    file.lock_shared()?;
    Ok(file)
}

/// Roda na abertura, quando nenhum job está em execução.
pub fn settle_downloads_at_startup(db: &LibraryDatabase, staging_root: &Path) -> ArgyResult<()> {
    for job in db.list_download_jobs()? {
        // Um job com problema não pode impedir o acerto dos demais.
        if let Err(err) = settle_job(db, &staging_root.join(&job.id), &job) {
            eprintln!("Download {} não foi acertado: {err}", job.id);
        }
    }
    Ok(())
}

fn settle_job(db: &LibraryDatabase, staging_dir: &Path, job: &DownloadJobRecord) -> ArgyResult<()> {
    if complete_if_indexed(db, staging_dir, job)? {
        return Ok(());
    }
    let is_finished = matches!(
        job.stage,
        DownloadJobStage::Completed | DownloadJobStage::Cancelled | DownloadJobStage::Failed
    );
    // `temp_video_path` só é gravado com o download completo: mesmo sem a
    // marca o vídeo fica, e quem decide apagar é o usuário.
    let is_retained = if is_finished {
        job.stage == DownloadJobStage::Failed && !job.temp_video_deleted && has_video_file(job)
    } else {
        has_video_file(job) || recall_retained_source(staging_dir).is_some()
    };
    if !is_retained {
        remove_leftover(db, staging_dir, job)?;
    }
    if is_finished {
        return Ok(());
    }
    let message = if is_retained {
        format!("{INTERRUPTED_MESSAGE} {RETAINED_VIDEO_NOTE}")
    } else {
        INTERRUPTED_MESSAGE.to_string()
    };
    fail_job(db, &job.id, &message)
}

// O app pode fechar depois de indexar o áudio e antes de concluir o job:
// repetir criaria a mesma mídia de novo.
fn complete_if_indexed(
    db: &LibraryDatabase,
    staging_dir: &Path,
    job: &DownloadJobRecord,
) -> ArgyResult<bool> {
    let Some(media_id) = job.result_media_id.as_deref() else {
        return Ok(false);
    };
    if job.stage == DownloadJobStage::Completed {
        return Ok(false);
    }
    let items = db.list_media_items(Default::default())?;
    let Some(item) = items.iter().find(|item| item.id == media_id) else {
        return Ok(false);
    };
    remove_leftover(db, staging_dir, job)?;
    db.mark_download_completed(&job.id, &item.title, &item.author, media_id, now_epoch_ms())?;
    db.append_download_event(
        &job.id,
        DownloadJobStage::Completed,
        "Áudio indexado na biblioteca SQLite.",
        now_epoch_ms(),
    )?;
    Ok(true)
}

fn remove_leftover(
    db: &LibraryDatabase,
    staging_dir: &Path,
    job: &DownloadJobRecord,
) -> ArgyResult<()> {
    let is_unconfirmed = job.temp_video_path.is_some() && !job.temp_video_deleted;
    if !is_unconfirmed && !staging_dir.exists() {
        return Ok(());
    }
    if is_unconfirmed {
        return delete_and_record(db, staging_dir, &job.id);
    }
    // Sem vídeo registrado não há o que confirmar nem o que avisar.
    let _ = remove_staging(staging_dir);
    Ok(())
}
