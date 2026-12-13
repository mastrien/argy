import '../../domain/argy_error.dart';
import '../../domain/sync/sync_listening_wire.dart';
import '../../domain/sync/sync_plan.dart';
import '../../domain/sync/sync_side_changes.dart';
import '../../domain/sync/sync_wire.dart';
import 'sync_connection.dart';
import 'sync_library_ports.dart';
import 'sync_ports.dart';

/// O que mudou neste celular e no computador.
final class SyncSummary {
  const SyncSummary({
    required this.newOnPhone,
    required this.newOnComputer,
    required this.updated,
    required this.isComplete,
    this.hasSyncedListening = true,
  });

  final int newOnPhone;
  final int newOnComputer;
  final int updated;

  /// `false` se o computador não reconheceu alguma faixa: a próxima
  /// sincronização compara de novo a partir do mesmo estado.
  final bool isComplete;

  /// `false` se só o tempo ouvido não foi trocado; a biblioteca foi.
  final bool hasSyncedListening;
}

/// Uma sincronização inteira (docs/spec-sync.md, seção 4).
final class SyncRunner {
  const SyncRunner({
    required this.connection,
    required this.client,
    required this.library,
    required this.bases,
    required this.listening,
    this.beforeRead,
    this.afterApply,
  });

  final SyncConnection connection;
  final SyncServerClientPort client;
  final SyncLibraryPort library;
  final SyncBaseStorePort bases;
  final SyncListeningPort listening;

  /// Grava o que ainda está só em memória (a posição que toca).
  final Future<void> Function()? beforeRead;

  /// Avisa quem guarda cópias das faixas, com os `id` trocados.
  final Future<void> Function(Map<String, String> renames)? afterApply;

  Future<SyncSummary> run() async {
    final pairing = await connection.reconnect();
    final server = pairing.urls.first;
    final serverId = pairing.serverId;
    if (serverId == null) {
      throw const ArgySyncRejectedError('Pareie o computador de novo.');
    }
    final computer = await client.fetchSnapshot(server, pairing.token);
    await beforeRead?.call();
    final plan = planSync(
      base: await bases.read(serverId),
      phone: await library.read(),
      pc: computer,
    );
    // O computador primeiro: se ele falhar, nada muda aqui.
    var isComplete = true;
    if (!plan.pc.isEmpty) {
      final unknown = await client.apply(
        server,
        pairing.token,
        encodeSyncChanges(plan.pc),
      );
      isComplete = unknown.isEmpty;
    }
    await library.apply(plan.renames, plan.phone);
    await afterApply?.call(plan.renames);
    // A base só avança quando os dois lados têm o mesmo.
    if (isComplete) await bases.save(serverId, plan.nextBase);
    // Depois de aplicar: as escutas já estão com os `id` do computador.
    final hasListening = await _syncListening(server, pairing.token, serverId);
    return _summarize(plan, isComplete, hasListening);
  }

  /// Uma falha aqui não desfaz nem esconde o que já sincronizou.
  Future<bool> _syncListening(Uri server, String token, String serverId) async {
    try {
      final sent = encodeSyncListening(
        await listening.deviceId(),
        await listening.ownRecords(),
      );
      final received = await client.exchangeListening(server, token, sent);
      await listening.replacePeer(serverId, received);
      return true;
    } on ArgyError {
      return false;
    }
  }

  SyncSummary _summarize(SyncPlan plan, bool isComplete, bool hasListening) {
    int updatedOn(SyncSideChanges side) =>
        side.updatedTracks.length +
        side.savedPlaylists.length +
        side.removedPlaylistIds.length +
        side.removedEntryIds.length;
    return SyncSummary(
      newOnPhone: plan.phone.newTracks.length,
      newOnComputer: plan.pc.newTracks.length,
      updated: updatedOn(plan.phone) + updatedOn(plan.pc),
      isComplete: isComplete,
      hasSyncedListening: hasListening,
    );
  }
}
