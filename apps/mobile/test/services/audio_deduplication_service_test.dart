import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/audio_deduplication_service.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/fake_audio_file_store.dart';
import '../support/fake_media_tools.dart';
import '../support/in_memory_download_workspace.dart';
import '../support/in_memory_library_ports.dart';

MediaItem _track(
  String id, {
  String? audioHash,
  int createdAtEpochMs = 10,
  String? coverArtPath,
  String? filePath,
}) => MediaItem(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: 'https://youtu.be/$id',
  sourceProvider: MediaSourceProvider.youtube,
  durationSeconds: 180,
  category: MediaCategory.music,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: filePath ?? '/music/$id.mp3',
  coverArtPath: coverArtPath,
  audioHash: audioHash,
  lastPositionSeconds: 0,
  createdAtEpochMs: createdAtEpochMs,
);

void main() {
  late InMemoryMediaLibrary library;
  late InMemoryDownloadWorkspace workspace;
  late FakeAudioFileStore files;
  late FakeMediaTools tools;
  late AudioDeduplicationService service;

  setUp(() {
    library = InMemoryMediaLibrary();
    workspace = InMemoryDownloadWorkspace();
    files = FakeAudioFileStore();
    tools = FakeMediaTools(workspace);
    service = AudioDeduplicationService(
      library: library,
      playlists: library,
      tools: tools,
      files: files,
      workspace: workspace,
    );
  });

  test('uma entrada sem áudio nem entra na verificação', () async {
    library.items.add(entryItem('cel'));

    final result = await service.scan(cancelToken: DownloadCancelToken());

    expect((result.totalItems, result.unreadableCount), (0, 0));
  });

  test(
    'scan faz backfill de hashes nulos, ignora ilegíveis e agrupa duplicatas',
    () async {
      final sameHash = 'a' * 64;
      library.items.addAll([
        _track('old', createdAtEpochMs: 10),
        _track('dup', audioHash: sameHash, createdAtEpochMs: 20),
        _track('unique', audioHash: 'b' * 64, createdAtEpochMs: 30),
        _track('missing', createdAtEpochMs: 40),
      ]);
      files.files['/music/old.mp3'] = List.filled(1000, 1);
      files.files['/music/dup.mp3'] = List.filled(2048, 2);
      files.files['/music/unique.mp3'] = List.filled(500, 3);
      tools.audioHashesByPath['/music/old.mp3'] = sameHash;

      final progress = <(int, int)>[];
      final result = await service.scan(
        cancelToken: DownloadCancelToken(),
        onProgress: (done, total) => progress.add((done, total)),
      );

      expect(result.totalItems, 4);
      expect(result.hashedNewCount, 1);
      expect(result.unreadableCount, 1);
      expect(result.groups, hasLength(1));
      expect(result.groups.single.kept.id, 'old');
      expect(result.groups.single.reclaimableBytes, 2048);
      expect(
        library.items.firstWhere((item) => item.id == 'old').audioHash,
        sameHash,
      );
      expect(progress.last, (4, 4));
    },
  );

  test(
    'removeDuplicates migra playlists, respeita keptIdByHash e protege arquivo compartilhado',
    () async {
      final hash = 'c' * 64;
      library.items.addAll([
        _track(
          'old',
          audioHash: hash,
          createdAtEpochMs: 10,
          filePath: '/music/shared.mp3',
          coverArtPath: '/covers/shared.jpg',
        ),
        _track(
          'chosen',
          audioHash: hash,
          createdAtEpochMs: 20,
          filePath: '/music/shared.mp3',
          coverArtPath: '/covers/shared.jpg',
        ),
        _track(
          'extra',
          audioHash: hash,
          createdAtEpochMs: 30,
          filePath: '/music/extra.mp3',
          coverArtPath: '/covers/extra.jpg',
        ),
      ]);
      files.files['/music/shared.mp3'] = List.filled(1024, 1);
      files.files['/music/extra.mp3'] = List.filled(512, 2);
      workspace.files['/covers/shared.jpg'] = [1];
      workspace.files['/covers/extra.jpg'] = [2];
      await library.createPlaylist('p', 'Mix', 1);
      await library.addTracksToPlaylist('p', ['old', 'extra']);

      final scan = await service.scan(cancelToken: DownloadCancelToken());
      final cleanup = await service.removeDuplicates(
        scan.groups,
        keptIdByHash: {hash: 'chosen'},
        cancelToken: DownloadCancelToken(),
      );

      expect(cleanup.removedCount, 2);
      expect(cleanup.freedBytes, 512);
      expect(cleanup.failedTitles, isEmpty);
      expect(library.items.map((item) => item.id), ['chosen']);
      expect((await library.listPlaylistTracks('p')).map((t) => t.id), [
        'chosen',
      ]);
      expect(files.files.containsKey('/music/shared.mp3'), isTrue);
      expect(files.files.containsKey('/music/extra.mp3'), isFalse);
      expect(workspace.files.containsKey('/covers/shared.jpg'), isTrue);
      expect(workspace.files.containsKey('/covers/extra.jpg'), isFalse);
    },
  );

  test('scan cancelado no meio interrompe sem finalizar', () async {
    library.items.addAll([_track('a'), _track('b')]);
    files.files['/music/a.mp3'] = [1];
    files.files['/music/b.mp3'] = [2];
    final token = DownloadCancelToken();
    tools.onComputeAudioHash = (_) => token.cancel();

    await expectLater(
      service.scan(cancelToken: token),
      throwsA(isA<DownloadCancelled>()),
    );
  });
}
