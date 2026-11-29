abstract interface class DownloadWorkspacePort {
  String stagingDirectoryFor(String jobId);

  /// Grava o stream em `path` (criando as pastas) e devolve os bytes escritos.
  Future<int> writeVideoStream(String path, Stream<List<int>> bytes);

  Future<int?> fileSizeBytes(String path);

  Future<bool> stagingDirectoryExists(String jobId);

  Future<void> deleteStagingDirectory(String jobId);

  /// Copia a capa para `covers/<mediaId>.<ext>`, fora do staging.
  Future<String?> persistCover(String sourcePath, String mediaId);

  Future<void> ensureDirectory(String path);
}
