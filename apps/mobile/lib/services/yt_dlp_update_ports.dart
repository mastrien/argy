import 'download_cancel_token.dart';

/// Falhas são lançadas como `ArgyUpdateError`. As implementações limitam o
/// tempo de cada chamada e, ao desistir, param de gravar.
abstract interface class YtDlpReleaseSource {
  Future<String> fetchLatestChecksums();

  Future<void> downloadLatestBinary(String destinationPath);
}

abstract interface class YtDlpInstallation {
  /// Caminho do yt-dlp que o motor nativo executa.
  Future<String> binaryPath();

  Future<String> sha256Of(String path);

  /// Troca atômica: o destino é sempre o arquivo antigo ou o novo, inteiro.
  Future<void> replaceBinary(String stagedPath);

  Future<void> discard(String stagedPath);

  Future<DateTime?> loadLastCheck();

  Future<void> saveLastCheck(DateTime moment);
}

/// Envolve cada execução do yt-dlp.
abstract interface class YtDlpRunGuard {
  Future<T> run<T>(
    Future<T> Function() execution, {
    DownloadCancelToken? cancelToken,
  });
}

final class UnguardedYtDlpRuns implements YtDlpRunGuard {
  const UnguardedYtDlpRuns();

  @override
  Future<T> run<T>(
    Future<T> Function() execution, {
    DownloadCancelToken? cancelToken,
  }) => execution();
}
