import 'dart:developer';

import '../domain/downloads/download_job.dart';
import '../domain/downloads/download_job_stage.dart';
import '../domain/media/media_item.dart';
import 'download_job_recorder.dart';
import 'download_job_repository_port.dart';
import 'download_workspace_port.dart';
import 'media_library_port.dart';
import 'retained_source_store.dart';

const String interruptedJobMessage =
    'Interrompido: o aplicativo foi fechado durante o processamento.';
const String retainedVideoNote = 'O vídeo baixado foi mantido.';
const String missingRetainedVideoMessage =
    'O vídeo temporário não está mais no disco. Adicione o link de novo.';
const String unreadableRetainedVideoMessage =
    'Não foi possível ler os dados do vídeo mantido. Use "Apagar vídeo" e '
    'adicione o link de novo.';

/// O que fazer com os temporários de jobs que não estão na fila.
class RetainedDownloads {
  const RetainedDownloads({
    required this._repository,
    required this._workspace,
    required this._recorder,
    required this._store,
    required this._library,
  });

  final DownloadJobRepositoryPort _repository;
  final DownloadWorkspacePort _workspace;
  final DownloadJobRecorder _recorder;
  final RetainedSourceStore _store;
  final MediaLibraryPort _library;

  /// Roda na abertura do app, quando nenhum job está em execução. Nunca lança:
  /// um job com problema não pode impedir o app de abrir.
  Future<void> settleAtStartup(DownloadJob job) async {
    try {
      await _settle(job);
    } on Object catch (error) {
      log('Job ${job.id} não foi acertado: $error', name: 'argy.retained');
    }
  }

  Future<void> _settle(DownloadJob job) async {
    if (await _completeIfIndexed(job)) return;
    if (!job.stage.isTerminal) return _settleInterrupted(job);
    await _tidyFinished(job);
  }

  /// Devolve o job de volta à fila, ou `null` se ele não pode ser repetido.
  Future<DownloadJob?> reopen(String jobId) async {
    final job = await _repository.getJob(jobId);
    if (!job.hasRetainedVideo || await _completeIfIndexed(job)) return null;
    final source = await _store.recall(jobId);
    await _recorder.reopened(jobId, 'Nova tentativa com o vídeo já baixado.');
    if (source != null) return _repository.getJob(jobId);
    // A resposta fica no card: um aviso passageiro sumiria na atualização.
    // Sem os dados mas com o vídeo no disco, quem decide apagar é o usuário.
    if (await _hasVideoFile(job)) {
      await _recorder.failed(jobId, unreadableRetainedVideoMessage);
    } else if (await _discard(jobId)) {
      await _recorder.failed(jobId, missingRetainedVideoMessage);
    }
    return null;
  }

  Future<void> discard(String jobId) async {
    final job = await _repository.getJob(jobId);
    if (job.hasRetainedVideo) await _discard(jobId);
  }

  // O app pode morrer depois de indexar o áudio e antes de concluir o job:
  // repetir criaria a mesma mídia de novo.
  Future<bool> _completeIfIndexed(DownloadJob job) async {
    final mediaId = job.resultMediaId;
    if (mediaId == null || job.stage == DownloadJobStage.completed) {
      return false;
    }
    final items = await _library.listMediaItems(const MediaLibraryFilter());
    for (final item in items) {
      if (item.id != mediaId) continue;
      await _removeLeftover(job);
      await _recorder.completed(job.id, item.title, item.author, item.id);
      return true;
    }
    return false;
  }

  Future<void> _settleInterrupted(DownloadJob job) async {
    final isRetained =
        await _store.recall(job.id) != null || await _hasVideoFile(job);
    if (isRetained) {
      return _recorder.failed(
        job.id,
        '$interruptedJobMessage $retainedVideoNote',
      );
    }
    await _removeLeftover(job);
    await _recorder.failed(job.id, interruptedJobMessage);
  }

  // Sobras sem botão para apagar (exclusão que falhou) e cards que ainda
  // oferecem um vídeo que sumiu.
  Future<void> _tidyFinished(DownloadJob job) async {
    if (job.hasRetainedVideo && await _hasVideoFile(job)) return;
    await _removeLeftover(job);
  }

  // `tempVideoPath` só é gravado quando o download termina.
  Future<bool> _hasVideoFile(DownloadJob job) async {
    final path = job.tempVideoPath;
    return path != null && await _workspace.fileSizeBytes(path) != null;
  }

  /// Apaga o que sobrou sem mudar o estado do job.
  Future<void> _removeLeftover(DownloadJob job) async {
    final isUnconfirmed = job.tempVideoPath != null && !job.tempVideoDeleted;
    if (!isUnconfirmed && !await _workspace.stagingDirectoryExists(job.id)) {
      return;
    }
    try {
      await _workspace.deleteStagingDirectory(job.id);
    } on Object catch (error) {
      return _recorder.note(
        job.id,
        DownloadJobStage.cleaningTempVideo,
        'Falha ao apagar o vídeo temporário: $error',
      );
    }
    if (!job.tempVideoDeleted) await _recorder.tempVideoDeleted(job.id);
  }

  // A confirmação vale mesmo se a pasta já tinha sumido: o card precisa parar
  // de oferecer um vídeo que não existe.
  Future<bool> _discard(String jobId) async {
    try {
      await _workspace.deleteStagingDirectory(jobId);
    } on Object catch (error) {
      await _recorder.reopened(jobId, 'Apagando o vídeo temporário.');
      await _recorder.failed(
        jobId,
        'Falha ao apagar o vídeo temporário: $error',
      );
      return false;
    }
    await _recorder.tempVideoDeleted(jobId);
    return true;
  }
}
