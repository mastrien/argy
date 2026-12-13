import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/sync/peer_downloader.dart';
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

/// Um celular com entradas sem áudio e um computador que responde.
final class PeerDownloadRig {
  PeerDownloadRig();

  final FakeAudioFileStore files = FakeAudioFileStore();
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  final InMemoryMediaLibrary media = InMemoryMediaLibrary([]);
  final InMemorySyncPairingStore pairings = InMemorySyncPairingStore();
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
    hashAudio: (path) async => 'h' * 64,
  );

  Future<void> pair() async =>
      SyncConnection(client: server, store: pairings).pair(sampleSyncQr);

  void computerHas(List<String> ids, {bool audio = true}) => server.snapshot =
      library([for (final id in ids) track(id, audio: audio)]);
}
