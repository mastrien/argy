import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/download_workspace_port.dart';

const Set<String> _coverExtensions = {'jpg', 'jpeg', 'png', 'webp'};

typedef OutputFileOpener =
    Future<RandomAccessFile> Function(File file, FileMode mode);

Future<RandomAccessFile> _openOutputFile(File file, FileMode mode) =>
    file.open(mode: mode);

final class LocalDownloadWorkspace implements DownloadWorkspacePort {
  const LocalDownloadWorkspace({
    required this.stagingRoot,
    required this.coversRoot,
    this._openOutput = _openOutputFile,
  });

  final String stagingRoot;
  final String coversRoot;
  final OutputFileOpener _openOutput;

  @override
  String stagingDirectoryFor(String jobId) => '$stagingRoot/$jobId';

  @override
  Future<int> writeVideoStream(
    String path,
    Stream<List<int>> bytes, {
    bool append = false,
  }) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      // Sem `IOSink`: nele o erro de escrita escapa sem tratamento e o
      // `flush` seguinte nunca termina. Aqui ele surge no próprio chunk.
      final output = await _openOutput(
        file,
        append ? FileMode.append : FileMode.write,
      );
      var written = 0;
      try {
        await for (final chunk in bytes) {
          await output.writeFrom(chunk);
          written += chunk.length;
        }
        await output.flush();
      } finally {
        await output.close();
      }
      return written;
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError('Falha ao gravar o vídeo temporário: $error');
    } on IOException catch (error) {
      throw ArgyNetworkError('Falha ao receber o vídeo temporário: $error');
    }
  }

  @override
  Future<int?> fileSizeBytes(String path) async {
    final file = File(path);
    return await file.exists() ? file.length() : null;
  }

  @override
  Future<void> writeTextFile(String path, String content) async {
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(content, flush: true);
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError('Falha ao gravar $path: $error');
    }
  }

  @override
  Future<String?> readTextFile(String path) async {
    try {
      final file = File(path);
      return await file.exists() ? await file.readAsString() : null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> deleteFile(String path) => _translated('apagar', () async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  });

  @override
  Future<bool> stagingDirectoryExists(String jobId) =>
      Directory(stagingDirectoryFor(jobId)).exists();

  @override
  Future<void> deleteStagingDirectory(String jobId) =>
      _translated('apagar a pasta temporária', () async {
        final directory = Directory(stagingDirectoryFor(jobId));
        if (await directory.exists()) await directory.delete(recursive: true);
      });

  @override
  Future<String?> persistCover(String sourcePath, String mediaId) =>
      _translated('guardar a capa', () => _copyCover(sourcePath, mediaId));

  Future<String?> _copyCover(String sourcePath, String mediaId) async {
    final source = File(sourcePath);
    if (!await source.exists()) return null;
    await Directory(coversRoot).create(recursive: true);
    final dot = sourcePath.lastIndexOf('.');
    final extension = dot == -1
        ? 'jpg'
        : sourcePath.substring(dot + 1).toLowerCase();
    final safeExtension = _coverExtensions.contains(extension)
        ? extension
        : 'jpg';
    final destination = '$coversRoot/$mediaId.$safeExtension';
    await source.copy(destination);
    return destination;
  }

  @override
  Future<void> ensureDirectory(String path) =>
      _translated('criar a pasta', () async {
        await Directory(path).create(recursive: true);
      });

  Future<T> _translated<T>(String action, Future<T> Function() run) async {
    try {
      return await run();
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError('Não foi possível $action: $error');
    }
  }
}
