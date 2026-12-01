import 'dart:convert';

import 'package:argy/services/download_workspace_port.dart';

class InMemoryDownloadWorkspace implements DownloadWorkspacePort {
  final Map<String, List<int>> files = {};
  final Set<String> stagingDirectories = {};
  final Map<String, String> covers = {};
  final List<String> writeAttempts = [];
  bool failsOnDelete = false;
  Object? writeError;

  @override
  String stagingDirectoryFor(String jobId) => '/staging/$jobId';

  @override
  Future<int> writeVideoStream(
    String path,
    Stream<List<int>> bytes, {
    bool append = false,
  }) async {
    writeAttempts.add(path);
    if (writeError case final Object error) throw error;
    var written = 0;
    List<int>? target;
    await for (final chunk in bytes) {
      // O arquivo só existe depois do primeiro chunk, como no disco real.
      target ??= files[path] = [if (append) ...?files[path]];
      stagingDirectories.add(path.substring(0, path.lastIndexOf('/')));
      target.addAll(chunk);
      written += chunk.length;
    }
    return written;
  }

  void simulateToolOutput(String jobId, String fileName, List<int> bytes) {
    final directory = stagingDirectoryFor(jobId);
    stagingDirectories.add(directory);
    files['$directory/$fileName'] = bytes;
  }

  @override
  Future<int?> fileSizeBytes(String path) async => files[path]?.length;

  @override
  Future<void> writeTextFile(String path, String content) async {
    stagingDirectories.add(path.substring(0, path.lastIndexOf('/')));
    files[path] = utf8.encode(content);
  }

  @override
  Future<String?> readTextFile(String path) async {
    final bytes = files[path];
    return bytes == null ? null : utf8.decode(bytes);
  }

  @override
  Future<void> deleteFile(String path) async {
    files.remove(path);
    covers.remove(path);
  }

  @override
  Future<bool> stagingDirectoryExists(String jobId) async =>
      stagingDirectories.contains(stagingDirectoryFor(jobId));

  @override
  Future<void> deleteStagingDirectory(String jobId) async {
    if (failsOnDelete) throw StateError('arquivo em uso');
    final directory = stagingDirectoryFor(jobId);
    stagingDirectories.remove(directory);
    files.removeWhere((path, _) => path.startsWith('$directory/'));
  }

  @override
  Future<String?> persistCover(String sourcePath, String mediaId) async {
    if (!files.containsKey(sourcePath)) return null;
    final dot = sourcePath.lastIndexOf('.');
    final destination = '/covers/$mediaId${sourcePath.substring(dot)}';
    covers[destination] = sourcePath;
    return destination;
  }

  @override
  Future<void> ensureDirectory(String path) async {}
}
