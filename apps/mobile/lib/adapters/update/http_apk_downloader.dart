import 'dart:io';

import '../../domain/argy_error.dart';
import '../../services/update_ports.dart';

const int _maxRedirects = 5;

final class HttpApkDownloader implements ApkDownloaderPort {
  HttpApkDownloader({required this.directoryPath, HttpClient? client})
    : _client = (client ?? HttpClient())
        ..connectionTimeout = const Duration(seconds: 30);

  final String directoryPath;
  final HttpClient _client;

  @override
  Future<String> download(
    Uri url, {
    required DownloadProgressCallback onProgress,
  }) async {
    final file = File('$directoryPath/argy-update.apk');
    await file.parent.create(recursive: true);
    try {
      final response = await _open(url);
      final total = response.contentLength >= 0 ? response.contentLength : null;
      final sink = file.openWrite();
      var downloaded = 0;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          downloaded += chunk.length;
          onProgress(downloaded, total);
        }
      } finally {
        await sink.close();
      }
      return file.path;
    } on IOException catch (error) {
      await delete(file.path);
      throw ArgyUpdateError('Falha ao baixar o APK: $error');
    } on FormatException catch (error) {
      await delete(file.path);
      throw ArgyUpdateError('Resposta de download inválida: ${error.message}');
    } on ArgyUpdateError {
      await delete(file.path);
      rethrow;
    }
  }

  @override
  Future<void> delete(String apkPath) async {
    final file = File(apkPath);
    if (await file.exists()) await file.delete();
  }

  Future<HttpClientResponse> _open(Uri url) async {
    var target = url;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      final request = await _client.getUrl(target);
      request.followRedirects = false;
      final response = await request.close();
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (response.isRedirect && location != null) {
        await response.drain<void>();
        target = target.resolve(location);
        if (target.scheme != 'https') {
          throw const ArgyUpdateError('Redirecionamento do APK fora de HTTPS.');
        }
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw ArgyUpdateError(
          'Servidor recusou o download do APK (HTTP ${response.statusCode}).',
        );
      }
      return response;
    }
    throw const ArgyUpdateError('Redirecionamentos demais ao baixar o APK.');
  }
}
