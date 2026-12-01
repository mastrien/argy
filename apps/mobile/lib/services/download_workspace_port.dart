abstract interface class DownloadWorkspacePort {
  String stagingDirectoryFor(String jobId);

  /// Grava o stream em `path` (criando as pastas) e devolve os bytes escritos.
  /// Se o stream falhar, o que já chegou fica no disco. Falha de disco é
  /// `ArgyPersistenceError`; de rede, `ArgyNetworkError`.
  Future<int> writeVideoStream(
    String path,
    Stream<List<int>> bytes, {
    bool append = false,
  });

  Future<int?> fileSizeBytes(String path);

  /// Cria as pastas. Falhas são lançadas como `ArgyPersistenceError`.
  Future<void> writeTextFile(String path, String content);

  /// `null` quando o arquivo não existe ou não pode ser lido.
  Future<String?> readTextFile(String path);

  Future<void> deleteFile(String path);

  Future<bool> stagingDirectoryExists(String jobId);

  Future<void> deleteStagingDirectory(String jobId);

  /// Copia a capa para `covers/<mediaId>.<ext>`, fora do staging.
  Future<String?> persistCover(String sourcePath, String mediaId);

  Future<void> ensureDirectory(String path);
}
