import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';

import '../../domain/argy_error.dart';
import '../../domain/package/music_package_manifest.dart';
import '../../services/download_cancel_token.dart';
import '../../services/music_package_ports.dart';
import 'background_task.dart';

final class ZipMusicPackageReader implements MusicPackageReaderPort {
  const ZipMusicPackageReader({
    this.maxEntryBytes = maxPackageEntryBytes,
    this.maxTotalBytes = maxPackageTotalBytes,
  });

  final int maxEntryBytes;
  final int maxTotalBytes;

  @override
  Future<MusicPackageContents> open(String zipPath) async {
    final entryLimit = maxEntryBytes;
    final totalLimit = maxTotalBytes;
    final summary = await runInBackground<_PackageSummary>(
      (_) => _inspect(zipPath, entryLimit, totalLimit),
    );
    return _OpenZipPackage(zipPath, summary);
  }
}

/// O que importa de um zip depois de validado: o manifesto (como texto, que
/// atravessa isolates) e o tamanho de cada entrada.
final class _PackageSummary {
  const _PackageSummary(this.manifestJson, this.sizes);

  final String manifestJson;
  final Map<String, int> sizes;
}

_PackageSummary _inspect(String zipPath, int entryLimit, int totalLimit) {
  final input = InputFileStream(zipPath);
  try {
    final files = _regularFiles(_decode(input));
    final text = _manifestText(files);
    final manifest = _parseManifest(text);
    final sizes = <String, int>{};
    var total = 0;
    for (final track in manifest.tracks) {
      for (final name in [track.audioEntry, ?track.coverEntry]) {
        final file = files[name];
        if (file == null || file.size <= 0) {
          throw ArgyInvalidInputError(
            'O pacote lista "${track.title}", mas falta o arquivo $name.',
          );
        }
        // O Argy só grava sem compressão. O `archive` descomprime entradas
        // deflate inteiras na memória, então um zip "bomba" derrubaria o app.
        if (file.compression != CompressionType.none) {
          throw const ArgyInvalidInputError(
            'O pacote não foi gerado pelo Argy: os arquivos estão comprimidos.',
          );
        }
        if (file.size > entryLimit || (total += file.size) > totalLimit) {
          throw const ArgyInvalidInputError(
            'O pacote é grande demais para importar.',
          );
        }
        sizes[name] = file.size;
      }
    }
    return _PackageSummary(text, sizes);
  } on FileSystemException catch (error) {
    throw ArgyPersistenceError('Não foi possível abrir o arquivo: $error');
  } finally {
    input.closeSync();
  }
}

Archive _decode(InputFileStream input) {
  try {
    final decoder = ZipDecoder();
    final archive = decoder.decodeStream(input, verify: true);
    // O `Archive` descarta em silêncio uma entrada repetida; o índice do zip não.
    final names = [
      for (final header in decoder.directory.fileHeaders) header.filename,
    ];
    if (names.toSet().length != names.length) {
      throw const ArgyInvalidInputError('O zip repete o mesmo arquivo.');
    }
    return archive;
  } on ArchiveException {
    throw const ArgyInvalidInputError(
      'Não foi possível ler o arquivo: ele não é um .zip válido ou está '
      'corrompido.',
    );
  }
}

// Diretórios e links simbólicos nunca são conteúdo do pacote.
Map<String, ArchiveFile> _regularFiles(Archive archive) {
  final files = <String, ArchiveFile>{};
  for (final file in archive) {
    if (!file.isFile || file.isSymbolicLink) continue;
    if (files.containsKey(file.name)) {
      throw const ArgyInvalidInputError('O zip repete o mesmo arquivo.');
    }
    files[file.name] = file;
  }
  return files;
}

String _manifestText(Map<String, ArchiveFile> files) {
  final file = files[musicPackageManifestEntry];
  if (file == null) {
    throw const ArgyInvalidInputError(
      'O arquivo não é um pacote do Argy: falta o manifest.json.',
    );
  }
  if (file.size > maxPackageManifestBytes) {
    throw const ArgyInvalidInputError('O manifesto é grande demais.');
  }
  try {
    return utf8.decode(file.content);
  } on FormatException {
    throw const ArgyInvalidInputError('O manifesto não é um texto válido.');
  }
}

MusicPackageManifest _parseManifest(String text) {
  try {
    return MusicPackageManifest.fromJson(jsonDecode(text));
  } on FormatException {
    throw const ArgyInvalidInputError('O manifesto não é um JSON válido.');
  }
}

final class _OpenZipPackage implements MusicPackageContents {
  _OpenZipPackage(this._zipPath, this._summary)
    : manifest = _parseManifest(_summary.manifestJson);

  final String _zipPath;
  final _PackageSummary _summary;

  @override
  final MusicPackageManifest manifest;

  @override
  int sizeOf(String entry) => _summary.sizes[entry] ?? 0;

  @override
  Future<void> extractTo(
    String entry,
    String destinationPath, {
    DownloadCancelToken? cancelToken,
  }) async {
    if (!_summary.sizes.containsKey(entry)) {
      throw ArgyInvalidInputError('O pacote não tem o arquivo $entry.');
    }
    try {
      await runInBackground<bool>((_) {
        _extract(_zipPath, entry, destinationPath);
        return true;
      }, cancelToken: cancelToken);
    } on Object {
      await deletePartialFile(destinationPath);
      rethrow;
    }
  }

  @override
  Future<void> close() async {}
}

void _extract(String zipPath, String entry, String destinationPath) {
  final input = InputFileStream(zipPath);
  final output = OutputFileStream(destinationPath);
  try {
    final file = _regularFiles(_decode(input))[entry];
    if (file == null) {
      throw ArgyInvalidInputError('O pacote não tem o arquivo $entry.');
    }
    try {
      file.writeContent(output);
    } on ArchiveException {
      throw ArgyInvalidInputError('O arquivo $entry está corrompido.');
    }
    output.closeSync();
    if (File(destinationPath).lengthSync() != file.size) {
      throw ArgyInvalidInputError('O arquivo $entry está incompleto.');
    }
  } on FileSystemException catch (error) {
    throw ArgyPersistenceError('Não foi possível gravar o arquivo: $error');
  } finally {
    input.closeSync();
    output.closeSync();
  }
}
