import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/music_package_ports.dart';

import 'fake_audio_file_store.dart';
import 'in_memory_download_workspace.dart';

class FakeMusicPackageWriter implements MusicPackageWriterPort {
  final List<(String, MusicPackageManifest, List<PackageSourceFile>)> writes =
      [];
  Object? error;
  FakeAudioFileStore? store;

  @override
  Future<void> write(
    String zipPath,
    MusicPackageManifest manifest,
    List<PackageSourceFile> files, {
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  }) async {
    writes.add((zipPath, manifest, files));
    store?.files[zipPath] = [1, 2, 3];
    if (error case final Object failure) throw failure;
  }
}

/// Pacote aberto em memória: o "conteúdo" de cada entrada é o texto dela.
class FakeMusicPackageContents implements MusicPackageContents {
  FakeMusicPackageContents(
    this.manifest, {
    required this.store,
    required this.workspace,
  });

  @override
  final MusicPackageManifest manifest;
  final FakeAudioFileStore store;
  final InMemoryDownloadWorkspace workspace;
  final Map<String, Object> failures = {};
  final Map<String, Completer<void>> gates = {};
  final List<String> extracted = [];
  bool isClosed = false;

  @override
  int sizeOf(String entry) => entry.length;

  @override
  Future<void> extractTo(
    String entry,
    String destinationPath, {
    DownloadCancelToken? cancelToken,
  }) async {
    extracted.add(entry);
    final gate = gates[entry];
    if (gate != null) await gate.future;
    if (failures[entry] case final Object failure) {
      store.files[destinationPath] = [9];
      workspace.files[destinationPath] = [9];
      throw failure;
    }
    final bytes = entry.codeUnits;
    if (entry.startsWith('audio/')) {
      store.files[destinationPath] = bytes;
    } else {
      workspace.files[destinationPath] = bytes;
    }
  }

  @override
  Future<void> close() async => isClosed = true;
}

class FakeMusicPackageReader implements MusicPackageReaderPort {
  FakeMusicPackageReader(this.contents);

  final FakeMusicPackageContents contents;
  Object? error;

  @override
  Future<MusicPackageContents> open(String zipPath) async {
    if (error case final Object failure) throw failure;
    return contents;
  }
}

const ArgyInvalidInputError corruptedEntry = ArgyInvalidInputError(
  'O arquivo está corrompido.',
);
