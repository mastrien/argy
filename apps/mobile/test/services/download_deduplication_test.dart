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
    'download com hash já existente descarta cópia nova e aponta para original',
    () async {
      rig = await DownloadTestRig.create();
      final sharedHash = 'd' * 64;
      rig.tools.onComputeAudioHash = (path) {
        rig.tools.audioHashesByPath[path] ??= sharedHash;
      };

      final first = await rig.insertQueuedJob(
        id: 'dl-1',
        url: 'https://youtu.be/first',
      );
      await rig.pipeline.run(first, DownloadCancelToken());

      final original = (await rig.media.listMediaItems(
        const MediaLibraryFilter(),
      )).single;
      expect(original.audioHash, sharedHash);

      final second = await rig.insertQueuedJob(
        id: 'dl-2',
        url: 'https://youtu.be/second',
      );
      await rig.pipeline.run(second, DownloadCancelToken());

      final items = await rig.media.listMediaItems(const MediaLibraryFilter());
      expect(items, hasLength(1));
      expect(items.single.id, original.id);
      expect(rig.workspace.covers.keys, hasLength(1));

      final savedSecond = await rig.jobs.getJob('dl-2');
      expect(savedSecond.stage, DownloadJobStage.completed);
      expect(savedSecond.resultMediaId, original.id);
      expect(savedSecond.tempVideoDeleted, isTrue);

      final events = await rig.jobs.listEvents('dl-2');
      expect(events.last.message, contains('cópia duplicada descartada'));
    },
  );

  test(
    'backfill encontra faixa legada sem hash mesmo após troca de título e autor',
    () async {
      rig = await DownloadTestRig.create();
      final sharedHash = 'e' * 64;
      await rig.media.insertMediaItem(
        const NewMediaItemRecord(
          id: 'legacy-1',
          title: 'Título Editado Pelo Usuário',
          author: 'Outro Autor',
          sourceUrl: 'https://youtu.be/legacy',
          sourceProvider: MediaSourceProvider.youtube,
          durationSeconds: 240,
          audioFormat: AudioOutputFormat.mp3,
          bitrateKbps: 320,
          filePath: '/music/legacy-1.mp3',
          createdAtEpochMs: 1,
        ),
      );
      rig.workspace.files['/music/legacy-1.mp3'] = [1, 2, 3];
      rig.tools.onComputeAudioHash = (path) {
        rig.tools.audioHashesByPath[path] ??= sharedHash;
      };

      final job = await rig.insertQueuedJob(
        id: 'dl-retag',
        url: 'https://youtu.be/novo',
      );
      await rig.pipeline.run(job, DownloadCancelToken());

      final items = await rig.media.listMediaItems(const MediaLibraryFilter());
      expect(items, hasLength(1));
      expect(items.single.id, 'legacy-1');
      expect(items.single.audioHash, sharedHash);
      expect((await rig.jobs.getJob('dl-retag')).resultMediaId, 'legacy-1');
    },
  );
}
