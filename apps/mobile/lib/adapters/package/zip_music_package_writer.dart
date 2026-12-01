import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../../domain/argy_error.dart';
import '../../domain/package/music_package_manifest.dart';
import '../../services/download_cancel_token.dart';
import '../../services/music_package_ports.dart';
import 'background_task.dart';

final class ZipMusicPackageWriter implements MusicPackageWriterPort {
  const ZipMusicPackageWriter();

  @override
  Future<void> write(
    String zipPath,
    MusicPackageManifest manifest,
    List<PackageSourceFile> files, {
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  }) async {
    final manifestJson = jsonEncode(manifest.toJson());
    try {
      await runInBackground<bool>(
        (context) {
          _writeZip(zipPath, manifestJson, files, context);
          return true;
        },
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
    } on Object {
      await deletePartialFile(zipPath);
      rethrow;
    }
  }

  // Sem compressão: áudio e imagem já são comprimidos, e `store` grava direto
  // no disco, sem juntar o arquivo na memória.
  static void _writeZip(
    String zipPath,
    String manifestJson,
    List<PackageSourceFile> files,
    BackgroundContext context,
  ) {
    final encoder = ZipFileEncoder();
    try {
      File(zipPath).parent.createSync(recursive: true);
      encoder.create(zipPath, level: ZipFileEncoder.store);
      encoder.addArchiveFile(
        ArchiveFile.bytes(musicPackageManifestEntry, utf8.encode(manifestJson)),
      );
      for (var i = 0; i < files.length; i++) {
        context.throwIfCancelled();
        encoder.addFileSync(File(files[i].localPath), files[i].entry);
        context.report(i + 1, files.length);
      }
    } on FileSystemException catch (error) {
      throw ArgyPersistenceError('Não foi possível gravar o pacote: $error');
    } finally {
      // Fecha mesmo na falha: um arquivo aberto não pode ser apagado depois.
      encoder.closeSync();
    }
  }
}
