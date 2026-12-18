/// Arquivos de áudio da biblioteca. Falhas são `ArgyPersistenceError`.
abstract interface class AudioFileStorePort {
  /// `null` quando o arquivo não existe.
  Future<int?> sizeBytes(String path);

  /// Move `sourcePath` por cima de `targetPath` numa única operação.
  Future<void> replace(String sourcePath, String targetPath);

  Future<void> deleteIfExists(String path);

  /// Remove arquivos soltos na pasta cujo nome comece com `prefix` (ignora subpastas).
  Future<void> deleteFilesWithPrefix(String directoryPath, String prefix);
}
