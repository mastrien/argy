import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/audio_deduplication_service.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/entry_test_data.dart';
import '../support/fake_audio_file_store.dart';
import '../support/in_memory_download_workspace.dart';
import '../support/in_memory_library_ports.dart';

MediaItem _track(
  String id, {
  String? sourceUrl,
  MediaSourceProvider sourceProvider = MediaSourceProvider.youtube,
  int createdAtEpochMs = 10,
  String? coverArtPath,
  String? filePath,
}) => MediaItem(
  id: id,
  title: 'Faixa $id',
  author: 'Autor',
  sourceUrl: sourceUrl ?? 'https://youtu.be/$id',
  sourceProvider: sourceProvider,
  durationSeconds: 180,
  category: MediaCategory.music,
  isCategoryManual: false,
  audioFormat: AudioOutputFormat.mp3,
  bitrateKbps: 320,
  filePath: filePath ?? '/music/$id.mp3',
  coverArtPath: coverArtPath,
  lastPositionSeconds: 0,
  createdAtEpochMs: createdAtEpochMs,
);

void main() {
  late InMemoryMediaLibrary library;
  late InMemoryDownloadWorkspace workspace;
  late FakeAudioFileStore files;
  late AudioDeduplicationService service;

  setUp(() {
    library = InMemoryMediaLibrary();
    workspace = InMemoryDownloadWorkspace();
    files = FakeAudioFileStore();
    service = AudioDeduplicationService(
      library: library,
      playlists: library,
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
    'scan agrupa cópias pelo link canônico, ignora ilegíveis e links inválidos',
    () async {
      library.items.addAll([
        _track(
          'old',
          sourceUrl: 'https://youtu.be/sameId?si=1',
          createdAtEpochMs: 10,
        ),
        _track(
          'dup',
          sourceUrl: 'https://music.youtube.com/watch?v=sameId&list=PL1',
          createdAtEpochMs: 20,
        ),
        _track(
          'unique',
          sourceUrl: 'https://youtu.be/other',
          createdAtEpochMs: 30,
        ),
        _track(
          'missing',
          sourceUrl: 'https://youtu.be/miss',
          createdAtEpochMs: 40,
        ),
        _track(
          'badlink',
          sourceUrl: 'https://www.youtube.com/playlist?list=PL9',
          createdAtEpochMs: 50,
        ),
      ]);
      files.files['/music/old.mp3'] = List.filled(1000, 1);
      files.files['/music/dup.mp3'] = List.filled(2048, 2);
      files.files['/music/unique.mp3'] = List.filled(500, 3);
      files.files['/music/badlink.mp3'] = List.filled(500, 4);

      final progress = <(int, int)>[];
      final result = await service.scan(
        cancelToken: DownloadCancelToken(),
        onProgress: (done, total) => progress.add((done, total)),
      );

      expect(result.totalItems, 5);
      expect(result.unreadableCount, 2);
      expect(result.groups, hasLength(1));
      expect(result.groups.single.sourceKey, 'youtube:sameId');
      expect(result.groups.single.kept.id, 'old');
      expect(result.groups.single.reclaimableBytes, 2048);
      expect(progress.last, (5, 5));
    },
  );

  test(
    'removeDuplicates migra playlists, respeita keptIdBySourceKey e protege arquivo compartilhado',
    () async {
      library.items.addAll([
        _track(
          'old',
          sourceUrl: 'https://drive.google.com/file/d/drive99/view',
          sourceProvider: MediaSourceProvider.googleDrive,
          createdAtEpochMs: 10,
          filePath: '/music/shared.mp3',
          coverArtPath: '/covers/shared.jpg',
        ),
        _track(
          'chosen',
          sourceUrl: 'https://drive.google.com/open?id=drive99',
          sourceProvider: MediaSourceProvider.googleDrive,
          createdAtEpochMs: 20,
          filePath: '/music/shared.mp3',
          coverArtPath: '/covers/shared.jpg',
        ),
        _track(
          'extra',
          sourceUrl: 'https://drive.google.com/uc?id=drive99&export=download',
          sourceProvider: MediaSourceProvider.googleDrive,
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
        keptIdBySourceKey: const {'google_drive:drive99': 'chosen'},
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

  test('recusa remover se o arquivo da cópia mantida sumir do disco', () async {
    library.items.addAll([
      _track('keep', sourceUrl: 'https://youtu.be/same', createdAtEpochMs: 10),
      _track('copy', sourceUrl: 'https://youtu.be/same', createdAtEpochMs: 20),
    ]);
    files.files['/music/keep.mp3'] = List.filled(100, 1);
    files.files['/music/copy.mp3'] = List.filled(200, 2);

    final scan = await service.scan(cancelToken: DownloadCancelToken());
    files.files.remove('/music/keep.mp3');

    final cleanup = await service.removeDuplicates(
      scan.groups,
      cancelToken: DownloadCancelToken(),
    );

    expect(cleanup.removedCount, 0);
    expect(cleanup.failedTitles, ['Faixa copy']);
    expect(files.files.containsKey('/music/copy.mp3'), isTrue);
    expect(library.items, hasLength(2));
  });

  test('scan cancelado no meio interrompe sem finalizar', () async {
    library.items.addAll([_track('a'), _track('b')]);
    files.files['/music/a.mp3'] = [1];
    files.files['/music/b.mp3'] = [2];
    final token = DownloadCancelToken();

    await expectLater(
      service.scan(
        cancelToken: token,
        onProgress: (done, _) {
          if (done == 1) token.cancel();
        },
      ),
      throwsA(isA<DownloadCancelled>()),
    );
  });
}
