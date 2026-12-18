import 'dart:developer';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/audio_file_store_port.dart';

final class LocalAudioFileStore implements AudioFileStorePort {
  const LocalAudioFileStore();

  @override
  Future<int?> sizeBytes(String path) => _guard('ler', () async {
    final file = File(path);
    return await file.exists() ? file.length() : null;
  });

  @override
  Future<void> replace(String sourcePath, String targetPath) =>
      _guard('substituir', () async {
        await File(sourcePath).rename(targetPath);
      });

  @override
  Future<void> deleteIfExists(String path) => _guard('apagar', () async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<void> deleteFilesWithPrefix(
    String directoryPath,
    String prefix,
  ) async {
    final directory = Directory(directoryPath);
    if (!await directory.exists()) return;
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.path
            .split(Platform.pathSeparator)
            .last
            .split('/')
            .last;
        if (!name.startsWith(prefix)) continue;
        try {
          await entity.delete();
        } on FileSystemException catch (error) {
          log('Sobra $name não removida: $error', name: 'argy.files');
        }
      }
    } on FileSystemException catch (error) {
      log(
        'Sobras em $directoryPath não verificadas: $error',
        name: 'argy.files',
      );
    }
  }

  // No Android 11+, um app só altera os arquivos que ele mesmo criou: os de uma
  // instalação anterior do Argy deixam de pertencer a ele.
  Future<T> _guard<T>(String action, Future<T> Function() operation) async {
    try {
      return await operation();
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError(
        'Não foi possível $action o arquivo de áudio. O Android pode negar o '
        'acesso a arquivos de uma instalação anterior do app. ($error)',
      );
    }
  }
}
