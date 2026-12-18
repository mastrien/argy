import 'dart:async';
import 'dart:developer';

import '../../domain/argy_error.dart';
import '../../domain/media/audio_output_format.dart';
import '../../domain/media/media_item.dart';
import '../media_library_port.dart';
import 'sync_connection.dart';
import 'sync_media_ports.dart';

const Map<AudioOutputFormat, String> _audioTypes = {
  AudioOutputFormat.mp3: 'audio/mpeg',
  AudioOutputFormat.m4a: 'audio/mp4',
  AudioOutputFormat.opus: 'audio/ogg',
  AudioOutputFormat.flac: 'audio/flac',
};

const Map<String, String> _coverTypes = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

/// Atende os pedidos de "baixar do par" feitos no computador, que não pode
/// chamar o celular (docs/spec-sync.md, seção 5).
class PeerUploader {
  PeerUploader({
    required this.connection,
    required this.media,
    required this.library,
  });

  final SyncConnection connection;
  final SyncMediaClientPort media;
  final MediaLibraryPort library;

  bool _isServing = false;
  int _pendingUploads = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Avisa quando a quantidade de faixas sendo enviadas ao computador muda.
  Stream<void> get changes => _changes.stream;

  /// Quantas faixas ainda faltam enviar na rodada atual (`0` fora de envio).
  int get pendingUploadCount => _pendingUploads;

  void _setPendingUploads(int next) {
    if (next == _pendingUploads) return;
    _pendingUploads = next;
    _changes.add(null);
  }

  /// Conta ao computador o que falta aqui e envia o que ele pediu. Devolve
  /// quantas faixas foram.
  Future<int> serve() async {
    if (_isServing) return 0;
    _isServing = true;
    try {
      // Sem pareamento não há rede a procurar.
      if (await connection.savedPairing() == null) return 0;
      final pairing = await connection.reconnect();
      final server = pairing.urls.first;
      final items = await library.listMediaItems(const MediaLibraryFilter());
      final requested = await media.fetchRequests(server, pairing.token, [
        for (final item in items)
          if (!item.hasLocalAudio) item.id,
      ]);
      final here = {
        for (final item in items)
          if (item.hasLocalAudio) item.id: item,
      };
      final toSend = [for (final id in requested) ?here[id]];
      if (toSend.isEmpty) return 0;
      _setPendingUploads(toSend.length);
      var sent = 0;
      for (final item in toSend) {
        try {
          if (await _send(server, pairing.token, item)) sent++;
        } finally {
          if (_pendingUploads > 0) _setPendingUploads(_pendingUploads - 1);
        }
      }
      return sent;
    } finally {
      _isServing = false;
      _setPendingUploads(0);
    }
  }

  /// `false` se só esta faixa falhou. Falha de rede sobe: as outras também
  /// falhariam.
  Future<bool> _send(Uri server, String token, MediaItem item) async {
    await _sendCover(server, token, item);
    try {
      await media.upload(
        server,
        token,
        trackId: item.id,
        kind: SyncMediaKind.audio,
        filePath: item.filePath,
        contentType: _audioTypes[item.audioFormat]!,
      );
      return true;
    } on ArgyNetworkError {
      rethrow;
    } on ArgySyncRejectedError {
      rethrow;
    } on ArgyError catch (error) {
      log('Faixa ${item.id} não enviada: $error', name: 'argy.sync');
      return false;
    }
  }

  /// Vai antes do áudio e nunca o impede.
  Future<void> _sendCover(Uri server, String token, MediaItem item) async {
    final cover = item.coverArtPath;
    if (cover == null) return;
    final type = _coverTypes[cover.split('.').last.toLowerCase()];
    if (type == null) return;
    try {
      await media.upload(
        server,
        token,
        trackId: item.id,
        kind: SyncMediaKind.cover,
        filePath: cover,
        contentType: type,
      );
    } on ArgyError catch (error) {
      log('Capa de ${item.id} não enviada: $error', name: 'argy.sync');
    }
  }
}
