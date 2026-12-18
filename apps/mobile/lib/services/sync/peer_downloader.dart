import 'dart:async';
import 'dart:developer';

import '../../domain/argy_error.dart';
import '../../domain/downloads/audio_output_path.dart';
import '../../domain/media/media_item.dart';
import '../../domain/package/music_package_manifest.dart';
import '../../domain/sync/peer_difference.dart';
import '../../domain/sync/sync_id.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_pairing.dart';
import '../app_settings_port.dart';
import '../audio_file_store_port.dart';
import '../download_workspace_port.dart';
import '../media_library_port.dart';
import 'peer_transfer_log.dart';
import 'sync_connection.dart';
import 'sync_media_ports.dart';
import 'sync_ports.dart';

typedef AudioStreamHasher = Future<String> Function(String audioPath);

const Map<String, String> _coverExtensions = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

/// Traz do computador o áudio das faixas que aqui são só a entrada
/// (docs/spec-sync.md, seção 5).
class PeerDownloader {
  PeerDownloader({
    required this.connection,
    required this.client,
    required this.media,
    required this.library,
    required this.settings,
    required this.files,
    required this.workspace,
    required this.history,
    this.hashAudio,
    this.clock = _now,
  });

  final SyncConnection connection;
  final SyncServerClientPort client;
  final SyncMediaClientPort media;
  final MediaLibraryPort library;
  final AppSettingsPort settings;
  final AudioFileStorePort files;
  final DownloadWorkspacePort workspace;
  final AudioStreamHasher? hashAudio;
  final PeerTransferLogPort history;
  final int Function() clock;

  final Set<String> _running = {};
  final Map<int, double> _progress = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<String> _completed =
      StreamController<String>.broadcast();

  /// Avisa que o histórico ou o progresso mudou.
  Stream<void> get changes => _changes.stream;

  /// Faixas que passaram a ter o áudio aqui.
  Stream<String> get completed => _completed.stream;

  /// De 0 a 1, por registro do histórico em andamento.
  Map<int, double> get activeProgress => Map.unmodifiable(_progress);

  bool isDownloading(String trackId) => _running.contains(trackId);

  /// Quantas faixas estão sendo baixadas do computador agora.
  int get activeDownloadCount => _running.length;

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  Future<PeerDifference> compare() async {
    final (_, computer) = await _fetch();
    return comparePeerLibraries(await _items(), computer.tracks);
  }

  /// Preenche a entrada [trackId] com o arquivo do computador. O download fica
  /// no histórico, com sucesso ou com o motivo da falha.
  Future<void> download(String trackId, {TransferProgress? onProgress}) async {
    if (!_running.add(trackId)) {
      throw const ArgyInvalidInputError('Esta faixa já está sendo baixada.');
    }
    _changes.add(null);
    try {
      final entry = (await _items())
          .where((item) => item.id == trackId)
          .firstOrNull;
      if (entry == null || !isSafeSyncId(trackId)) {
        throw const ArgyNotFoundError(
          'Esta faixa não está mais na biblioteca. Sincronize de novo.',
        );
      }
      if (!entry.hasLocalAudio) await _recorded(entry, onProgress);
      _completed.add(trackId);
    } finally {
      _running.remove(trackId);
      _changes.add(null);
    }
  }

  Future<void> _recorded(MediaItem entry, TransferProgress? onProgress) async {
    final record = await history.start(entry.id, entry.title, clock());
    _changes.add(null);
    String? failure = 'O download foi interrompido.';
    try {
      final (pairing, computer) = await _fetch();
      final track = computer.tracks
          .where((track) => track.id == entry.id && track.hasAudio)
          .firstOrNull;
      if (track == null) {
        throw const ArgyNotFoundError(
          'O computador não tem o áudio desta faixa. Sincronize de novo.',
        );
      }
      await _fill(pairing, track, entry, (received, total) {
        _report(record, received, total);
        onProgress?.call(received, total);
      });
      failure = null;
    } on ArgyError catch (error) {
      failure = error.message;
      rethrow;
    } finally {
      _progress.remove(record);
      await _finishRecord(record, failure);
    }
  }

  /// O histórico não desmente um download que deu certo.
  Future<void> _finishRecord(int record, String? failure) async {
    try {
      await history.finish(record, failure: failure);
    } on ArgyError catch (error) {
      log('Histórico do download não gravado: $error', name: 'argy.sync');
    }
    _changes.add(null);
  }

  void _report(int record, int received, int total) {
    if (total <= 0) return;
    final next = received / total;
    // Um aviso por ponto percentual basta.
    if (next - (_progress[record] ?? 0) < 0.01 && next < 1) return;
    _progress[record] = next;
    _changes.add(null);
  }

  Future<(SyncPairing, SyncLibrary)> _fetch() async {
    final pairing = await connection.reconnect();
    final computer = await client.fetchSnapshot(
      pairing.urls.first,
      pairing.token,
    );
    return (pairing, computer);
  }

  Future<List<MediaItem>> _items() =>
      library.listMediaItems(const MediaLibraryFilter());

  Future<void> _fill(
    SyncPairing pairing,
    SyncTrack track,
    MediaItem entry,
    TransferProgress? onProgress,
  ) async {
    final directory = (await settings.loadAppSettings()).outputDirectory;
    await workspace.ensureDirectory(directory);
    // O formato é o do arquivo que vem, não o que a entrada anotou.
    final audioPath = buildAudioOutputPath(
      outputDirectory: directory,
      title: entry.title,
      mediaId: entry.id,
      format: track.audioFormat,
    );
    final temporary = importTempPathFor(audioPath);
    String? coverPath;
    var isPromoted = false;
    var isStored = false;
    try {
      await media.download(
        pairing.urls.first,
        pairing.token,
        trackId: track.id,
        kind: SyncMediaKind.audio,
        targetPath: temporary,
        onProgress: onProgress,
      );
      final audioHash = await _hashOf(temporary) ?? track.audioHash;
      await files.replace(temporary, audioPath);
      isPromoted = true;
      if (track.hasCover) coverPath = await _fetchCover(pairing, track.id);
      isStored = await library.fillEmptyEntry(
        entry.id,
        _record(entry, track, audioPath, coverPath, audioHash),
      );
      if (!isStored) {
        throw const ArgyInvalidInputError(
          'A faixa mudou durante o download. Sincronize de novo.',
        );
      }
    } finally {
      await files.deleteIfExists(temporary);
      // Só o que este download criou: já podia haver um arquivo com o nome.
      if (isPromoted && !isStored) {
        await files.deleteIfExists(audioPath);
        if (coverPath != null) await workspace.deleteFile(coverPath);
      }
    }
  }

  NewMediaItemRecord _record(
    MediaItem entry,
    SyncTrack track,
    String audioPath,
    String? coverPath,
    String? audioHash,
  ) => NewMediaItemRecord(
    id: entry.id,
    title: entry.title,
    author: entry.author,
    sourceUrl: entry.sourceUrl,
    sourceProvider: entry.sourceProvider,
    durationSeconds: track.durationSeconds,
    audioFormat: track.audioFormat,
    bitrateKbps: track.bitrateKbps,
    filePath: audioPath,
    coverArtPath: coverPath,
    audioHash: audioHash,
    createdAtEpochMs: entry.createdAtEpochMs,
  );

  /// Sem o hash a faixa toca igual; só a comparação com outras fica pior.
  Future<String?> _hashOf(String audioPath) async {
    try {
      return await hashAudio?.call(audioPath);
    } on ArgyError catch (error) {
      log('Hash do áudio não calculado: $error', name: 'argy.sync');
      return null;
    }
  }

  /// Uma capa que falha não impede a música.
  Future<String?> _fetchCover(SyncPairing pairing, String trackId) async {
    final staging = 'peer-$trackId';
    final directory = workspace.stagingDirectoryFor(staging);
    final received = '$directory/cover';
    try {
      await workspace.ensureDirectory(directory);
      final type = await media.download(
        pairing.urls.first,
        pairing.token,
        trackId: trackId,
        kind: SyncMediaKind.cover,
        targetPath: received,
      );
      final extension = _coverExtensions[type];
      if (extension == null) return null;
      final named = '$received.$extension';
      await files.replace(received, named);
      return await workspace.persistCover(named, trackId);
    } on ArgyError catch (error) {
      log('Capa não baixada: $error', name: 'argy.sync');
      return null;
    } finally {
      await _discardStaging(staging);
    }
  }

  Future<void> _discardStaging(String staging) async {
    try {
      await workspace.deleteStagingDirectory(staging);
    } on ArgyError catch (error) {
      log('Pasta temporária não removida: $error', name: 'argy.sync');
    }
  }
}
