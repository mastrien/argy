import '../../domain/argy_error.dart';
import '../../domain/sync/sync_pairing.dart';
import 'sync_ports.dart';

/// Pareia com o computador e reencontra o endereço que responde.
final class SyncConnection {
  const SyncConnection({required this.client, required this.store});

  final SyncServerClientPort client;
  final SyncPairingStorePort store;

  Future<SyncPairing?> savedPairing() => store.read();

  /// Só grava o que de fato respondeu: um QR ruim não apaga o pareamento atual.
  Future<SyncPairing> pair(String qrText) => _connect(parseSyncPairing(qrText));

  /// Confere o computador já pareado.
  Future<SyncPairing> reconnect() async {
    final pairing = await store.read();
    if (pairing == null) {
      throw const ArgyNotFoundError('Nenhum computador pareado.');
    }
    return _connect(pairing, isStillWanted: () => _isSaved(pairing));
  }

  // A rede demora: o usuário pode ter despareado ou lido outro QR.
  Future<bool> _isSaved(SyncPairing pairing) async =>
      (await store.read())?.token == pairing.token;

  Future<void> unpair() => store.clear();

  Future<SyncPairing> _connect(
    SyncPairing pairing, {
    Future<bool> Function()? isStillWanted,
  }) async {
    ArgyError? failure;
    for (final url in pairing.urls) {
      try {
        final info = await client.fetchInfo(url, pairing.token);
        _checkServer(pairing, info);
        final connected = pairing.connectedTo(url, serverId: info.serverId);
        if (isStillWanted != null && !await isStillWanted()) {
          throw const ArgyNotFoundError('O pareamento mudou. Tente de novo.');
        }
        await store.save(connected);
        return connected;
      } on ArgySyncRejectedError catch (error) {
        failure = error;
      } on ArgyNetworkError catch (error) {
        // Uma recusa diz mais que um endereço sem resposta.
        failure = failure is ArgySyncRejectedError ? failure : error;
      }
    }
    throw failure ??
        const ArgyNetworkError('O computador não tem endereço conhecido.');
  }

  void _checkServer(SyncPairing pairing, SyncServerInfo info) {
    if (info.protocolVersion != syncProtocolVersion) {
      throw const ArgySyncRejectedError(
        'O computador usa outra versão da sincronização. Atualize o Argy.',
      );
    }
    if (pairing.serverId != null && pairing.serverId != info.serverId) {
      throw const ArgySyncRejectedError(
        'Outro computador respondeu neste endereço. Leia o QR de novo.',
      );
    }
  }
}
