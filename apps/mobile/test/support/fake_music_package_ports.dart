import 'dart:async';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/services/app_settings_port.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:argy/services/media_library_port.dart';
import 'package:argy/services/music_package_exporter.dart';
import 'package:argy/services/music_package_importer.dart';
import 'package:argy/services/music_package_services.dart';
import 'package:argy/services/package_file_picker_port.dart';
import 'package:argy/services/music_package_ports.dart';

import 'fake_audio_file_store.dart';
import 'in_memory_download_workspace.dart';
import 'package_test_data.dart';

class FakeMusicPackageWriter implements MusicPackageWriterPort {
  final List<(String, MusicPackageManifest, List<PackageSourceFile>)> writes =
      [];
  Object? error;
  FakeAudioFileStore? store;
  Completer<void>? gate;
  bool sawCancelled = false;

  @override
  Future<void> write(
    String zipPath,
    MusicPackageManifest manifest,
    List<PackageSourceFile> files, {
    required DownloadCancelToken cancelToken,
    PackageProgress? onProgress,
  }) async {
    writes.add((zipPath, manifest, files));
    if (gate case final Completer<void> pending) await pending.future;
    sawCancelled = cancelToken.isCancelled;
    if (sawCancelled) throw DownloadCancelled(cancelToken.reason);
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
  Completer<void>? gate;

  @override
  Future<MusicPackageContents> open(String zipPath) async {
    if (gate case final Completer<void> pending) await pending.future;
    if (error case final Object failure) throw failure;
    return contents;
  }
}

const ArgyInvalidInputError corruptedEntry = ArgyInvalidInputError(
  'O arquivo está corrompido.',
);

class FakePackageFilePicker implements PackageFilePickerPort {
  String? path;
  Object? error;
  int picks = 0;

  @override
  Future<String?> pickPackageZip() async {
    picks++;
    if (error case final Object failure) throw failure;
    return path;
  }
}

/// Serviços de pacote sem arquivos de verdade, para os testes que só precisam
/// montar o app.
MusicPackageServices buildFakeMusicPackageServices(
  MediaLibraryPort library,
  AppSettingsPort settings,
) {
  final files = FakeAudioFileStore();
  final workspace = InMemoryDownloadWorkspace();
  return MusicPackageServices(
    exporter: MusicPackageExporter(
      writer: FakeMusicPackageWriter()..store = files,
      files: files,
      appVersion: '0.0.0',
    ),
    importer: MusicPackageImporter(
      reader: FakeMusicPackageReader(
        FakeMusicPackageContents(
          packageManifest([]),
          store: files,
          workspace: workspace,
        ),
      ),
      library: library,
      settings: settings,
      files: files,
      workspace: workspace,
      newId: (prefix) => '$prefix-fake',
    ),
    picker: FakePackageFilePicker(),
    files: files,
  );
}
