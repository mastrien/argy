import 'dart:async';
import 'dart:convert';

import 'package:argy/services/yt_dlp_update_ports.dart';
import 'package:crypto/crypto.dart';

const String fakeBinaryPath = '/ytdlp/yt-dlp';

String _hashOf(String content) =>
    sha256.convert(utf8.encode(content)).toString();

/// Arquivos em memória: o conteúdo faz o papel do binário.
class FakeYtDlpInstallation implements YtDlpInstallation {
  final Map<String, String> files = {fakeBinaryPath: 'antigo'};
  final List<String> operations = [];
  DateTime? lastCheck;
  Completer<void>? replaceGate;
  Object? replaceError;
  int replaceCount = 0;
  bool throwsSynchronously = false;

  String get installedContent => files[fakeBinaryPath]!;
  set installedContent(String value) => files[fakeBinaryPath] = value;

  @override
  Future<String> binaryPath() async => fakeBinaryPath;

  @override
  Future<String> sha256Of(String path) async => _hashOf(files[path]!);

  @override
  Future<void> replaceBinary(String stagedPath) {
    if (throwsSynchronously) throw StateError('troca síncrona');
    return _replace(stagedPath);
  }

  Future<void> _replace(String stagedPath) async {
    await replaceGate?.future;
    if (replaceError case final Object error) throw error;
    replaceCount++;
    operations.add('replace');
    installedContent = files.remove(stagedPath)!;
  }

  @override
  Future<void> discard(String stagedPath) async {
    operations.add('discard');
    files.remove(stagedPath);
  }

  @override
  Future<DateTime?> loadLastCheck() async => lastCheck;

  @override
  Future<void> saveLastCheck(DateTime moment) async {
    operations.add('saveLastCheck');
    lastCheck = moment;
  }
}

class FakeYtDlpRelease implements YtDlpReleaseSource {
  FakeYtDlpRelease(this._installation);

  final FakeYtDlpInstallation _installation;
  String binaryContent = 'novo';
  String checksums = '${'0' * 64}  yt-dlp.exe\n${_hashOf('novo')}  yt-dlp\n';
  Object? checksumError;
  Object? downloadError;
  Completer<void>? downloadGate;
  int checksumFetches = 0;
  int binaryDownloads = 0;

  @override
  Future<String> fetchLatestChecksums() async {
    checksumFetches++;
    if (checksumError case final Object error) throw error;
    return checksums;
  }

  @override
  Future<void> downloadLatestBinary(String destinationPath) async {
    binaryDownloads++;
    _installation.files[destinationPath] = 'parcial';
    await downloadGate?.future;
    if (downloadError case final Object error) throw error;
    _installation.files[destinationPath] = binaryContent;
  }
}
