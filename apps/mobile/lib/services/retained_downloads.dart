import '../domain/downloads/download_job.dart';
import 'download_job_recorder.dart';
import 'download_job_repository_port.dart';
import 'download_workspace_port.dart';
import 'retained_source_store.dart';

const String interruptedJobMessage =
    'Interrompido: o aplicativo foi fechado durante o processamento.';
const String retainedVideoNote = 'O vídeo baixado foi mantido.';
const String missingRetainedVideoMessage =
    'O vídeo temporário não está mais no disco. Adicione o link de novo.';

/// O que fazer com os temporários de jobs que não estão na fila.
class RetainedDownloads {
  const RetainedDownloads({
    required this._repository,
    required this._workspace,
    required this._recorder,
    required this._store,
  });

  final DownloadJobRepositoryPort _repository;
  final DownloadWorkspacePort _workspace;
  final DownloadJobRecorder _recorder;
  final RetainedSourceStore _store;

  /// Job que ficou em andamento quando o app foi fechado não tem mais quem o
  /// execute: vira falha explicada, e só um download completo é mantido.
  Future<void> settleInterrupted(String jobId) async {
    if (await _store.recall(jobId) != null) {
      return _recorder.failed(
        jobId,
        '$interruptedJobMessage $retainedVideoNote',
      );
    }
    await _deleteStaging(jobId);
    await _recorder.failed(jobId, interruptedJobMessage);
  }

  /// Devolve o job de volta à fila, ou `null` se ele não pode ser repetido.
  Future<DownloadJob?> reopen(String jobId) async {
    final job = await _repository.getJob(jobId);
    if (!job.hasRetainedVideo) return null;
    final source = await _store.recall(jobId);
    await _recorder.reopened(jobId, 'Nova tentativa com o vídeo já baixado.');
    if (source != null) return _repository.getJob(jobId);
    // A resposta fica no card: um aviso passageiro sumiria na atualização.
    if (await _discard(jobId)) {
      await _recorder.failed(jobId, missingRetainedVideoMessage);
    }
    return null;
  }

  Future<void> discard(String jobId) async {
    final job = await _repository.getJob(jobId);
    if (job.hasRetainedVideo) await _discard(jobId);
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

  Future<void> _deleteStaging(String jobId) async {
    if (await _workspace.stagingDirectoryExists(jobId)) await _discard(jobId);
  }
}
