import '../domain/argy_error.dart';
import '../domain/package/music_package_manifest.dart';
import 'download_cancel_token.dart';
import 'download_workspace_port.dart';
import 'music_package_ports.dart';

/// Grava a capa de uma faixa do pacote; `null` se não há ou não presta.
Future<String?> extractPackageCover(
  DownloadWorkspacePort workspace,
  MusicPackageContents contents,
  PackageTrack track,
  String mediaId,
  DownloadCancelToken cancelToken,
) async {
  final entry = track.coverEntry;
  if (entry == null) return null;
  final staging = 'import-$mediaId';
  final directory = workspace.stagingDirectoryFor(staging);
  final source = '$directory/${entry.split('/').last}';
  try {
    await workspace.ensureDirectory(directory);
    await contents.extractTo(entry, source, cancelToken: cancelToken);
    return await workspace.persistCover(source, mediaId);
  } on ArgyInvalidInputError {
    // Uma capa ruim não impede a música.
    return null;
  } finally {
    await workspace.deleteStagingDirectory(staging);
  }
}
