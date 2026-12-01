import '../domain/argy_error.dart';
import 'download_cancel_token.dart';
import 'google_drive_transfer.dart';

/// Parada além do prazo ou erro de leitura viram falha de rede.
Stream<List<int>> watchDriveBody(Stream<List<int>> body, Duration stallLimit) =>
    body
        .timeout(stallLimit)
        .handleError(
          (Object error) => throw ArgyNetworkError(
            'Conexão com o Drive interrompida: $error',
          ),
          test: (error) => error is! ArgyError,
        );

/// Devolve os bytes já lidos para a inspeção e depois o restante do corpo.
Stream<List<int>> replayHeadThenRest(
  List<int> head,
  Stream<List<int>> Function() rest,
) async* {
  yield head;
  yield* rest();
}

/// Informa o progresso e interrompe no próximo chunk se o job foi cancelado.
Stream<List<int>> trackDriveProgress(
  Stream<List<int>> chunks,
  GoogleDriveTransfer transfer,
  int alreadyReceived,
) {
  var received = alreadyReceived;
  return chunks.map((chunk) {
    if (transfer.cancelToken.isCancelled) {
      throw DownloadCancelled(transfer.cancelToken.reason);
    }
    received += chunk.length;
    final total = transfer.totalBytes;
    if (total != null && total > 0) {
      transfer.onProgress(received * 100 ~/ total);
    }
    return chunk;
  });
}
