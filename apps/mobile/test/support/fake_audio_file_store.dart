import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/audio_file_store_port.dart';

/// Arquivos de áudio em memória, com o registro das operações.
class FakeAudioFileStore implements AudioFileStorePort {
  final Map<String, List<int>> files = {};
  final List<String> operations = [];
  Object? replaceError;
  Object? deleteError;
  Completer<void>? sizeGate;

  @override
  Future<int?> sizeBytes(String path) async {
    await sizeGate?.future;
    return files[path]?.length;
  }

  @override
  Future<void> replace(String sourcePath, String targetPath) async {
    operations.add('replace $sourcePath -> $targetPath');
    if (replaceError case final Object error) throw error;
    final content = files.remove(sourcePath);
    if (content == null) throw const ArgyPersistenceError('origem ausente');
    files[targetPath] = content;
  }

  @override
  Future<void> deleteIfExists(String path) async {
    operations.add('delete $path');
    if (deleteError case final Object error) throw error;
    files.remove(path);
  }

  @override
  Future<void> deleteFilesWithPrefix(
    String directoryPath,
    String prefix,
  ) async {
    final normalized = directoryPath.endsWith('/')
        ? directoryPath
        : '$directoryPath/';
    final matching = files.keys.where((path) {
      if (!path.startsWith(normalized)) return false;
      final remainder = path.substring(normalized.length);
      return !remainder.contains('/') && remainder.startsWith(prefix);
    }).toList();
    for (final path in matching) {
      await deleteIfExists(path);
    }
  }
}
