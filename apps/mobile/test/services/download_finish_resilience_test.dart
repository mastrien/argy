import 'package:argy/domain/downloads/download_job_stage.dart';
import 'package:argy/services/media_tools_port.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/test_services.dart';

void main() {
  test(
    'falha ao gravar a etapa de limpeza ainda apaga o temporário e grava o terminal',
    () async {
      final stack = TestServices();
      addTearDown(stack.queue.dispose);
      stack.jobs.failingStage = DownloadJobStage.cleaningTempVideo;
      stack.tools.probedEntries = const [
        ProbedMediaEntry(
          url: 'https://www.youtube.com/watch?v=v1',
          title: 'Faixa',
          author: 'Canal',
          durationSeconds: 100,
        ),
      ];

      final job = (await stack.queue.enqueue('https://youtu.be/v1')).single;
      await stack.queue.whenIdle();

      final saved = await stack.jobs.getJob(job.id);
      expect(saved.stage, DownloadJobStage.completed);
      expect(saved.tempVideoDeleted, isTrue);
      expect(await stack.workspace.stagingDirectoryExists(job.id), isFalse);
    },
  );
}
