import 'dart:developer';

import '../../domain/argy_error.dart';
import '../../domain/downloads/audio_output_path.dart';
import '../../domain/media/media_item.dart';
import '../../domain/package/music_package_manifest.dart';
import '../../domain/sync/peer_difference.dart';
import '../../domain/sync/sync_library.dart';
import '../../domain/sync/sync_pairing.dart';
import '../app_settings_port.dart';
import '../audio_file_store_port.dart';
import '../download_workspace_port.dart';
import '../media_library_port.dart';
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
    this.hashAudio,
  });

  final SyncConnection connection;
  final SyncServerClientPort client;
  final SyncMediaClientPort media;
  final MediaLibraryPort library;
  final AppSettingsPort settings;
  final AudioFileStorePort files;
  final DownloadWorkspacePort workspace;
  final AudioStreamHasher? hashAudio;

  final Set<String> _running = {};

  Future<PeerDifference> compare() async {
    final (_, computer) = await _fetch();
    return comparePeerLibraries(await _items(), computer.tracks);
  }

  /// Preenche a entrada [trackId] com o arquivo do computador.
  Future<void> download(String trackId, {TransferProgress? onProgress}) async {
    if (!_running.add(trackId)) {
      throw const ArgyInvalidInputError('Esta faixa já está sendo baixada.');
    }
    try {
      final (pairing, computer) = await _fetch();
      final track = computer.tracks
          .where((track) => track.id == trackId && track.hasAudio)
          .firstOrNull;
      if (track == null) {
        throw const ArgyNotFoundError(
          'O computador não tem o áudio desta faixa. Sincronize de novo.',
        );
      }
      final entry = (await _items())
          .where((item) => item.id == trackId && !item.hasLocalAudio)
          .firstOrNull;
      if (entry == null) return;
      await _fill(pairing, track, entry, onProgress);
    } finally {
      _running.remove(trackId);
    }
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
      if (!isStored) {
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
      await workspace.deleteStagingDirectory(staging);
    }
  }
}
