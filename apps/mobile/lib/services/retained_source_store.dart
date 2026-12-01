import 'dart:convert';
import 'dart:developer';

import '../domain/argy_error.dart';
import 'download_workspace_port.dart';
import 'downloaded_source.dart';

const String retainedSourceManifestName = 'retained_source.json';

/// Marca, na própria pasta temporária, um vídeo baixado por inteiro. Só ele
/// sobrevive a uma falha; apagar a pasta apaga a marca junto.
class RetainedSourceStore {
  const RetainedSourceStore(this._workspace);

  final DownloadWorkspacePort _workspace;

  String _manifestPath(String jobId) =>
      '${_workspace.stagingDirectoryFor(jobId)}/$retainedSourceManifestName';

  // Sem a marca o download segue normalmente, só não poderá ser reaproveitado.
  Future<void> remember(String jobId, DownloadedSource source) async {
    try {
      await _workspace.writeTextFile(
        _manifestPath(jobId),
        jsonEncode({
          'videoPath': source.videoPath,
          'title': source.title,
          'author': source.author,
          'durationSeconds': source.durationSeconds,
          'coverPath': source.coverPath,
        }),
      );
    } on ArgyError catch (error) {
      log('Vídeo não marcado para retomada: $error', name: 'argy.retained');
    }
  }

  /// `null` quando não há marca legível ou o vídeo sumiu do disco.
  Future<DownloadedSource?> recall(String jobId) async {
    final text = await _workspace.readTextFile(_manifestPath(jobId));
    if (text == null) return null;
    final source = _parse(text);
    if (source == null) return null;
    final size = await _workspace.fileSizeBytes(source.videoPath);
    return size == null || size == 0 ? null : source;
  }

  Future<void> forget(String jobId) =>
      _workspace.deleteFile(_manifestPath(jobId));

  DownloadedSource? _parse(String text) {
    try {
      if (jsonDecode(text) case {
        'videoPath': final String videoPath,
        'title': final String title,
        'author': final String author,
        'durationSeconds': final int durationSeconds,
        'coverPath': final String? coverPath,
      }) {
        return DownloadedSource(
          videoPath: videoPath,
          title: title,
          author: author,
          durationSeconds: durationSeconds,
          coverPath: coverPath,
        );
      }
      return null;
    } on FormatException {
      return null;
    }
  }
}
