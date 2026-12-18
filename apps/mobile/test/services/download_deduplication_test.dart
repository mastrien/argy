import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/download_test_rig.dart';

void main() {
  late DownloadTestRig rig;

  tearDown(() => rig.close());

  test(
    'download de link canônico já existente pula antes de baixar ou converter',
    () async {
      rig = await DownloadTestRig.create();
      final savedHash = 'd' * 64;
      rig.tools.onComputeAudioHash = (path) {
        rig.tools.audioHashesByPath[path] ??= savedHash;
      };

      final first = await rig.insertQueuedJob(
        id: 'dl-1',
        url: 'https://youtu.be/vid123?si=abc',
      );
      await rig.pipeline.run(first, DownloadCancelToken());

      final original = (await rig.media.listMediaItems(
        const MediaLibraryFilter(),
      )).single;
      expect(original.audioHash, savedHash);
      expect(rig.tools.downloadStarts, hasLength(1));

      final second = await rig.insertQueuedJob(
        id: 'dl-2',
        url: 'https://www.youtube.com/watch?v=vid123&list=PL9&index=2',
      );
      await rig.pipeline.run(second, DownloadCancelToken());

      final items = await rig.media.listMediaItems(const MediaLibraryFilter());
      expect(items, hasLength(1));
      expect(items.single.id, original.id);
      expect(rig.tools.downloadStarts, hasLength(1));

      final savedSecond = await rig.jobs.getJob('dl-2');
      expect(savedSecond.stage, DownloadJobStage.completed);
      expect(savedSecond.resultMediaId, original.id);

      final events = await rig.jobs.listEvents('dl-2');
      expect(events.last.message, contains('Link já existia'));
    },
  );

  test(
    'link de vídeo diferente baixa mesmo se o hash de áudio coincidir',
    () async {
      rig = await DownloadTestRig.create();
      final sameHash = 'e' * 64;
      rig.tools.onComputeAudioHash = (path) {
        rig.tools.audioHashesByPath[path] ??= sameHash;
      };

      final first = await rig.insertQueuedJob(
        id: 'dl-a',
        url: 'https://youtu.be/videoA',
      );
      await rig.pipeline.run(first, DownloadCancelToken());

      final second = await rig.insertQueuedJob(
        id: 'dl-b',
        url: 'https://youtu.be/videoB',
      );
      await rig.pipeline.run(second, DownloadCancelToken());

      final items = await rig.media.listMediaItems(const MediaLibraryFilter());
      expect(items, hasLength(2));
      expect(rig.tools.downloadStarts, hasLength(2));
    },
  );

  test(
    'entrada sem áudio do Sync com o mesmo link canônico não é pulada e é preenchida',
    () async {
      rig = await DownloadTestRig.create();
      await rig.media.insertMediaItem(
        const NewMediaItemRecord(
          id: 'from-pc',
          title: 'Faixa do PC',
          author: 'Autor',
          sourceUrl: 'https://www.youtube.com/watch?v=syncVid1',
          sourceProvider: MediaSourceProvider.youtube,
          durationSeconds: 240,
          audioFormat: AudioOutputFormat.mp3,
          bitrateKbps: 320,
          filePath: '',
          createdAtEpochMs: 1,
        ),
      );

      final job = await rig.insertQueuedJob(
        id: 'dl-fill',
        url: 'https://youtu.be/syncVid1?si=xyz',
      );
      await rig.pipeline.run(job, DownloadCancelToken());

      final items = await rig.media.listMediaItems(const MediaLibraryFilter());
      expect(items, hasLength(1));
      expect(items.single.id, 'from-pc');
      expect(items.single.hasLocalAudio, isTrue);
      expect(rig.tools.downloadStarts, hasLength(1));
      expect((await rig.jobs.getJob('dl-fill')).resultMediaId, 'from-pc');
    },
  );
}
