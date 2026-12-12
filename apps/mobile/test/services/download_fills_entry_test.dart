import 'package:argy/domain/media/media_item.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/download_test_rig.dart';
import '../support/entry_test_data.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('baixar o mesmo link preenche a entrada', () async {
    final rig = await DownloadTestRig.create();
    addTearDown(rig.close);
    rig.tools.downloadedDurationSeconds = 200;
    await rig.media.insertMediaItem(entryRecord('cel'));
    final job = await rig.insertQueuedJob();

    await rig.pipeline.run(job, DownloadCancelToken());

    final items = await rig.media.listMediaItems(const MediaLibraryFilter());
    expect(items.single.id, 'cel');
    expect(items.single.title, 'Meu nome');
    expect(items.single.hasLocalAudio, isTrue);
    expect(items.single.filePath, rig.tools.conversions.single.outputAudioPath);
    expect((await rig.jobs.getJob(job.id)).resultMediaId, 'cel');
    expect(rig.tools.conversions.single.title, 'Meu nome');
    expect(rig.tools.conversions.single.author, 'Minha banda');
  });
}
