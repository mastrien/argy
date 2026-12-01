import '../domain/package/music_package_manifest.dart';
import 'download_cancel_token.dart';

/// Arquivo que entra no pacote: `entry` é o nome dentro do zip.
final class PackageSourceFile {
  const PackageSourceFile({required this.entry, required this.localPath});

  final String entry;
  final String localPath;
}

typedef PackageProgress = void Function(int done, int total);

/// Falhas são lançadas como `ArgyPersistenceError`; cancelar, como
/// `DownloadCancelled`.
abstract interface class MusicPackageWriterPort {
  /// Grava `zipPath` por inteiro ou nada: em falha ou cancelamento o arquivo
  /// parcial é apagado.
  Future<void> write(
    String zipPath,
    MusicPackageManifest manifest,
    List<PackageSourceFile> files, {
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  });
}

/// Pacote aberto para leitura. O conteúdo só é gravado em caminhos escolhidos
/// pelo app, nunca em nomes vindos do zip.
abstract interface class MusicPackageContents {
  MusicPackageManifest get manifest;

  /// Bytes de uma entrada listada no manifesto.
  int sizeOf(String entry);

  /// Falha com `ArgyInvalidInputError` se o conteúdo estiver corrompido. O
  /// destino parcial é apagado em qualquer falha ou cancelamento.
  Future<void> extractTo(
    String entry,
    String destinationPath, {
    DownloadCancelToken? cancelToken,
  });

  Future<void> close();
}

abstract interface class MusicPackageReaderPort {
  /// Falhas de formato são `ArgyInvalidInputError`: não é um zip, sem
  /// manifesto, manifesto inválido, entrada listada ausente ou fora do padrão.
  Future<MusicPackageContents> open(String zipPath);
}
