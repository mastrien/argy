import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import '../../domain/argy_error.dart';
import '../../services/download_cancel_token.dart';

/// Tipo do erro de domínio, para atravessar a fronteira entre isolates.
enum _FailureKind { invalidInput, persistence, cancelled, unexpected }

typedef BackgroundReport = void Function(int done, int total);

/// Lançada pela tarefa quando [BackgroundContext.isCancelled] vira verdadeiro.
final class BackgroundCancelled implements Exception {
  const BackgroundCancelled();
}

/// O que a tarefa enxerga no outro isolate.
final class BackgroundContext {
  const BackgroundContext._(this._report, this._cancelMarker);

  final BackgroundReport _report;
  final String _cancelMarker;

  void report(int done, int total) => _report(done, total);

  /// O isolate principal avisa o cancelamento criando um arquivo marcador:
  /// uma tarefa que copia arquivos de forma síncrona não recebe mensagens.
  bool get isCancelled => File(_cancelMarker).existsSync();

  void throwIfCancelled() {
    if (isCancelled) throw const BackgroundCancelled();
  }
}

/// Só o que atravessa para o isolate: a tarefa e as portas. Uma função criada
/// dentro de [runInBackground] levaria junto o `Completer` e as outras
/// variáveis do escopo, que não podem ser enviados.
final class _Job {
  const _Job(this.task, this.port, this.cancelMarker);

  final Object? Function(BackgroundContext context) task;
  final SendPort port;
  final String cancelMarker;
}

void _run(_Job job) {
  try {
    final context = BackgroundContext._(
      (done, total) => job.port.send((done, total)),
      job.cancelMarker,
    );
    job.port.send((true, job.task(context)));
  } on BackgroundCancelled {
    job.port.send((_FailureKind.cancelled, ''));
  } on ArgyInvalidInputError catch (error) {
    job.port.send((_FailureKind.invalidInput, error.message));
  } on ArgyPersistenceError catch (error) {
    job.port.send((_FailureKind.persistence, error.message));
  } on Object catch (error) {
    job.port.send((_FailureKind.unexpected, '$error'));
  }
}

/// Roda `task` em outro isolate: o `archive` copia arquivos de forma
/// síncrona, e no isolate principal uma faixa grande travaria a tela. Cancelar
/// é cooperativo (a tarefa consulta [BackgroundContext.isCancelled]) porque
/// matar o isolate deixaria o arquivo aberto, e no Windows ele não poderia ser
/// apagado. Quem chama apaga o arquivo parcial depois.
///
/// `task` só pode capturar valores simples (textos, números, listas e objetos
/// de dados), pois é enviada ao outro isolate.
Future<T> runInBackground<T extends Object?>(
  T Function(BackgroundContext context) task, {
  DownloadCancelToken? cancelToken,
  BackgroundReport? onProgress,
}) async {
  if (cancelToken?.isCancelled ?? false) {
    throw DownloadCancelled(cancelToken!.reason);
  }
  final marker = File(
    '${Directory.systemTemp.path}/argy-cancel-${identityHashCode(task)}-'
    '${DateTime.now().microsecondsSinceEpoch}',
  );
  final messages = ReceivePort();
  final result = Completer<T>();
  final exited = ReceivePort();
  await Isolate.spawn<_Job>(
    _run,
    _Job(task, messages.sendPort, marker.path),
    onExit: exited.sendPort,
  );
  final exitSeen = Completer<void>();
  exited.listen((_) async {
    if (!exitSeen.isCompleted) exitSeen.complete();
    // Dá tempo de uma resposta enviada pouco antes de sair ser entregue.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (result.isCompleted) return;
    result.completeError(
      const ArgyPersistenceError(
        'O processamento do pacote foi interrompido inesperadamente.',
      ),
    );
  });
  final stopListening = cancelToken?.onCancel(() {
    if (!marker.existsSync()) marker.createSync();
  });
  messages.listen((Object? message) {
    if (result.isCompleted) return;
    switch (message) {
      case (final int done, final int total):
        onProgress?.call(done, total);
      case (true, final Object? value):
        result.complete(value as T);
      case (final _FailureKind kind, final String text):
        result.completeError(_failure(kind, text, cancelToken));
    }
  });
  try {
    final value = await result.future;
    if (cancelToken?.isCancelled ?? false) {
      throw DownloadCancelled(cancelToken!.reason);
    }
    return value;
  } finally {
    stopListening?.call();
    messages.close();
    await exitSeen.future.timeout(_exitTimeout, onTimeout: () {});
    exited.close();
    if (marker.existsSync()) marker.deleteSync();
  }
}

const Duration _exitTimeout = Duration(seconds: 5);

Object _failure(_FailureKind kind, String text, DownloadCancelToken? token) =>
    switch (kind) {
      _FailureKind.invalidInput => ArgyInvalidInputError(text),
      _FailureKind.persistence => ArgyPersistenceError(text),
      _FailureKind.cancelled => DownloadCancelled(token?.reason ?? ''),
      _FailureKind.unexpected => ArgyPersistenceError(
        'Falha inesperada ao processar o pacote: $text',
      ),
    };

/// Apaga um arquivo parcial deixado por uma tarefa que falhou ou foi
/// cancelada. No Windows o sistema pode soltar o arquivo com algum atraso,
/// então tenta de novo antes de desistir.
Future<void> deletePartialFile(String path) async {
  final file = File(path);
  for (var attempt = 0; attempt < 20; attempt++) {
    try {
      if (file.existsSync()) file.deleteSync();
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
