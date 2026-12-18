import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/peer_transfer.dart';
import 'package:argy/services/sync/peer_downloader.dart';
import 'package:argy/services/sync/peer_transfer_log.dart';
import 'package:argy/services/sync/sync_connection.dart';
import 'package:argy/services/sync/sync_media_ports.dart';

import '../domain/sync/sync_test_support.dart';
import 'fake_audio_file_store.dart';
import 'fake_sync_ports.dart';
import 'in_memory_download_workspace.dart';
import 'in_memory_library_ports.dart';

/// Entrega [contents] gravando no [files] falso, como o cliente de verdade.
final class FakeSyncMediaClient implements SyncMediaClientPort {
  FakeSyncMediaClient(this.files);

  final FakeAudioFileStore files;
  final List<(String, SyncMediaKind)> requested = [];
  final Map<SyncMediaKind, ArgyError> failures = {};
  String coverType = 'image/png';

  /// Enquanto não completar, o download não termina.
  Completer<void>? gate;

  /// Enquanto não completar, o envio não termina.
  Completer<void>? uploadGate;

  /// O que o computador pede, e o que se respondeu que falta aqui.
  List<String> requestedByComputer = const [];
  final List<List<String>> reportedMissing = [];
  final List<(String, SyncMediaKind, String, String)> uploads = [];
  final Map<String, ArgyError> uploadFailures = {};

  @override
  Future<List<String>> fetchRequests(
    Uri server,
    String token,
    List<String> missingAudio,
  ) async {
    reportedMissing.add(missingAudio);
    await gate?.future;
    return requestedByComputer;
  }

  @override
  Future<void> upload(
    Uri server,
    String token, {
    required String trackId,
    required SyncMediaKind kind,
    required String filePath,
    required String contentType,
  }) async {
    await uploadGate?.future;
    if (uploadFailures['$trackId/${kind.name}'] case final error?) throw error;
    uploads.add((trackId, kind, filePath, contentType));
  }

  @override
  Future<String> download(
    Uri server,
    String token, {
    required String trackId,
    required SyncMediaKind kind,
    required String targetPath,
    TransferProgress? onProgress,
  }) async {
    requested.add((trackId, kind));
    onProgress?.call(1, 2);
    files.files[targetPath] = [1];
    await gate?.future;
    if (failures[kind] case final error?) throw error;
    onProgress?.call(2, 2);
    files.files[targetPath] = [1, 2];
    return kind == SyncMediaKind.cover ? coverType : 'audio/mpeg';
  }
}

final class InMemoryPeerTransferLog implements PeerTransferLogPort {
  final List<PeerTransfer> transfers = [];

  @override
  Future<int> start(String trackId, String title, int atEpochMs) async {
    final id = transfers.length + 1;
    transfers.add(
      PeerTransfer(
        id: id,
        title: title,
        startedAtEpochMs: atEpochMs,
        status: PeerTransferStatus.running,
      ),
    );
    return id;
  }

  @override
  Future<void> finish(int id, {String? failure}) async {
    final started = transfers[id - 1];
    transfers[id - 1] = PeerTransfer(
      id: id,
      title: started.title,
      startedAtEpochMs: started.startedAtEpochMs,
      status: failure == null
          ? PeerTransferStatus.done
          : PeerTransferStatus.failed,
      message: failure,
    );
  }

  @override
  Future<List<PeerTransfer>> recent({int limit = 50}) async =>
      transfers.reversed.take(limit).toList();

  @override
  Future<void> recoverInterrupted() async {}
}

/// Um celular com entradas sem áudio e um computador que responde.
final class PeerDownloadRig {
  PeerDownloadRig();

  final FakeAudioFileStore files = FakeAudioFileStore();
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  final InMemoryMediaLibrary media = InMemoryMediaLibrary([]);
  final InMemorySyncPairingStore pairings = InMemorySyncPairingStore();
  final InMemoryPeerTransferLog history = InMemoryPeerTransferLog();
  final FakeSyncServerClient server = FakeSyncServerClient()
    ..answers['http://192.168.0.10:7420'] = sampleServerInfo;
  late final FakeSyncMediaClient transfers = FakeSyncMediaClient(files);

  late final PeerDownloader downloader = PeerDownloader(
    connection: SyncConnection(client: server, store: pairings),
    client: server,
    media: transfers,
    library: media,
    settings: InMemoryAppSettings(),
    files: files,
    workspace: workspace,
    history: history,
    hashAudio: (path) async => 'h' * 64,
  );

  Future<void> pair() async =>
      SyncConnection(client: server, store: pairings).pair(sampleSyncQr);

  void computerHas(List<String> ids, {bool audio = true}) => server.snapshot =
      library([for (final id in ids) track(id, audio: audio)]);
}
