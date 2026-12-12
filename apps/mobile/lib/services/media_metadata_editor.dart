import 'dart:developer';

import '../domain/argy_error.dart';
import '../domain/downloads/media_tool_arguments.dart';
import '../domain/media/media_item.dart';
import '../domain/media/media_metadata_edit.dart';
import '../domain/media/media_playback_padding.dart';
import 'audio_file_store_port.dart';
import 'media_library_port.dart';
import 'media_tools_port.dart';

/// Edita título e autor no arquivo de áudio e na biblioteca. O original só é
/// substituído por uma cópia completa; capa, áudio e origem não mudam.
class MediaMetadataEditor {
  MediaMetadataEditor({
    required this._library,
    required this._tools,
    required this._files,
  });

  final MediaLibraryPort _library;
  final MediaToolsPort _tools;
  final AudioFileStorePort _files;
  final Set<String> _editing = {};

  Future<MediaItem> apply(MediaItem item, MediaMetadataEdit edit) async {
    // Duas escritas no mesmo temporário corromperiam a cópia.
    if (!_editing.add(item.id)) {
      throw const ArgyInvalidInputError('Esta faixa já está sendo editada.');
    }
    try {
      final padding = validateMediaPlaybackPadding(
        startSeconds: edit.playbackStartSeconds,
        endSeconds: edit.playbackEndSeconds,
        durationSeconds: item.durationSeconds,
      );
      // Uma entrada sem áudio não tem tags para regravar.
      if (item.hasLocalAudio && edit.hasAudioTagChangesFor(item)) {
        await _rewriteFile(item, edit);
      }
      // Se o banco falhar aqui, salvar de novo conclui: a escrita é repetível.
      return await _library.updateMediaMetadata(
        item.id,
        title: edit.title,
        author: edit.author,
        playbackPadding: padding,
      );
    } finally {
      _editing.remove(item.id);
    }
  }

  Future<void> _rewriteFile(MediaItem item, MediaMetadataEdit edit) async {
    final path = item.filePath;
    if (await _files.sizeBytes(path) == null) {
      throw ArgyNotFoundError('O arquivo de áudio não está mais em $path.');
    }
    final temp = retagTempPathFor(path);
    try {
      await _tools.rewriteAudioTags(
        AudioTagRewriteSpec(
          inputAudioPath: path,
          outputAudioPath: temp,
          title: edit.title,
          author: edit.author,
          audioFormat: item.audioFormat,
        ),
      );
      if ((await _files.sizeBytes(temp) ?? 0) == 0) {
        throw const ArgyToolExecutionError(
          'O ffmpeg não gerou o arquivo com os novos dados.',
        );
      }
      await _files.replace(temp, path);
    } finally {
      await _discardLeftover(temp);
    }
  }

  // A limpeza não pode esconder o erro que interrompeu a edição.
  Future<void> _discardLeftover(String temp) async {
    try {
      await _files.deleteIfExists(temp);
    } on ArgyError catch (error) {
      log('Cópia temporária não apagada: $error', name: 'argy.metadata');
    }
  }
}
