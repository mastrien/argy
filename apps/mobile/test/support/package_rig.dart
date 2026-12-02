import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/audio_hash_catalog.dart';
import 'package:argy/services/music_package_exporter.dart';
import 'package:argy/services/music_package_importer.dart';
import 'package:argy/services/music_package_services.dart';
import 'package:argy/domain/package/music_package_manifest.dart';

import 'fake_audio_file_store.dart';
import 'fake_media_tools.dart';
import 'fake_music_package_ports.dart';
import 'in_memory_download_workspace.dart';
import 'in_memory_library_ports.dart';

/// Biblioteca, configurações e serviços de pacote em memória, ligados entre si.
class PackageRig {
  PackageRig(
    List<PackageTrack> tracks, {
    Iterable<MediaItem> library = const [],
  }) : library = InMemoryMediaLibrary(library),
       settings = InMemoryAppSettings() {
    settings.stored = settings.stored.copyWith(outputDirectory: '/music/Argy');
    contents = FakeMusicPackageContents(
      MusicPackageManifest(
        createdAtEpochMs: 1,
        appVersion: '0.2.0',
        tracks: tracks,
      ),
      store: files,
      workspace: workspace,
    );
    reader = FakeMusicPackageReader(contents);
    writer = FakeMusicPackageWriter()..store = files;
  }

  final InMemoryMediaLibrary library;
  final InMemoryAppSettings settings;
  final FakeAudioFileStore files = FakeAudioFileStore();
  final InMemoryDownloadWorkspace workspace = InMemoryDownloadWorkspace();
  late final FakeMediaTools tools = FakeMediaTools(workspace);
  final FakePackageFilePicker picker = FakePackageFilePicker();
  late final FakeMusicPackageContents contents;
  late final FakeMusicPackageReader reader;
  late final FakeMusicPackageWriter writer;
  var _ids = 0;

  MusicPackageServices get services => MusicPackageServices(
    exporter: MusicPackageExporter(
      writer: writer,
      files: files,
      appVersion: '0.2.0',
      clock: () => DateTime(2026, 12, 1, 10),
    ),
    importer: MusicPackageImporter(
      reader: reader,
      library: library,
      settings: settings,
      files: files,
      workspace: workspace,
      hashes: AudioHashCatalog(
        library: library,
        tools: tools,
        fileSizeBytes: files.sizeBytes,
      ),
      newId: (prefix) => '$prefix-${++_ids}',
    ),
    picker: picker,
    files: files,
  );
}
