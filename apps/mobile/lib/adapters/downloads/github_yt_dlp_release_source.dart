import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/yt_dlp_update_ports.dart';

const String _latestReleaseBase =
    'https://github.com/yt-dlp/yt-dlp/releases/latest/download';
const int _maxChecksumBytes = 64 * 1024;
const int _maxBinaryBytes = 20 * 1024 * 1024;

/// Lê a release estável oficial pelos endereços de download, sem a API do
/// GitHub (que limita requisições anônimas por IP).
final class GitHubYtDlpReleaseSource implements YtDlpReleaseSource {
  GitHubYtDlpReleaseSource({
    this._baseUrl = _latestReleaseBase,
    this._checksumTimeout = const Duration(seconds: 20),
    this._binaryTimeout = const Duration(minutes: 2),
  });

  final String _baseUrl;
  final Duration _checksumTimeout;
  final Duration _binaryTimeout;

  @override
  Future<String> fetchLatestChecksums() async {
    final bytes = <int>[];
    await _download(
      'SHA2-256SUMS',
      _checksumTimeout,
      _maxChecksumBytes,
      (chunks) => chunks.forEach(bytes.addAll),
    );
    return utf8.decode(bytes, allowMalformed: true);
  }

  @override
  Future<void> downloadLatestBinary(String destinationPath) => _download(
    'yt-dlp',
    _binaryTimeout,
    _maxBinaryBytes,
    // `pipe` fecha o arquivo antes de terminar, inclusive em erro.
    (chunks) => chunks.pipe(File(destinationPath).openWrite()),
  );

  // Fechar o cliente à força interrompe a conexão: depois do prazo nada
  // continua sendo gravado.
  Future<void> _download(
    String asset,
    Duration timeout,
    int maxBytes,
    Future<void> Function(Stream<List<int>> chunks) consume,
  ) async {
    final client = HttpClient()..connectionTimeout = timeout;
    final deadline = Timer(timeout, () => client.close(force: true));
    try {
      final request = await client.getUrl(Uri.parse('$_baseUrl/$asset'));
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw ArgyUpdateError('HTTP ${response.statusCode} ao baixar $asset.');
      }
      await consume(_limited(response, maxBytes, asset));
    } on IOException catch (error) {
      throw ArgyUpdateError('Falha ao baixar $asset: $error');
    } finally {
      deadline.cancel();
      client.close(force: true);
    }
  }

  Stream<List<int>> _limited(
    Stream<List<int>> source,
    int maxBytes,
    String asset,
  ) async* {
    var total = 0;
    await for (final chunk in source) {
      total += chunk.length;
      if (total > maxBytes) {
        throw ArgyUpdateError('$asset passou de $maxBytes bytes.');
      }
      yield chunk;
    }
  }
}
