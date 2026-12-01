import 'dart:convert';

import 'package:argy/services/download_workspace_port.dart';

class InMemoryDownloadWorkspace implements DownloadWorkspacePort {
  final Map<String, List<int>> files = {};
  final Set<String> stagingDirectories = {};
  final Map<String, String> covers = {};
  final List<String> writeAttempts = [];
  bool failsOnDelete = false;

  @override
  String stagingDirectoryFor(String jobId) => '/staging/$jobId';

  @override
  Future<int> writeVideoStream(String path, Stream<List<int>> bytes) async {
    writeAttempts.add(path);
    final collected = <int>[];
    await for (final chunk in bytes) {
      collected.addAll(chunk);
    }
    files[path] = collected;
    stagingDirectories.add(path.substring(0, path.lastIndexOf('/')));
    return collected.length;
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
  Future<void> deleteFile(String path) async => files.remove(path);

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
