/// Arquivos de áudio da biblioteca. Falhas são `ArgyPersistenceError`.
abstract interface class AudioFileStorePort {
  /// `null` quando o arquivo não existe.
  Future<int?> sizeBytes(String path);

  /// Move `sourcePath` por cima de `targetPath` numa única operação.
  Future<void> replace(String sourcePath, String targetPath);

  Future<void> deleteIfExists(String path);
}
