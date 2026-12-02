import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/media_item.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_library_ports.dart';
import '../support/package_rig.dart';
import '../support/package_test_data.dart';

void main() {
  test(
    'exportar inclui audioHash e manifesto legado sem hash continua válido',
    () async {
      final hash = 'f' * 64;
      final item = MediaItem(
        id: 'm1',
        title: 'Faixa',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/1',
        sourceProvider: sampleMediaItem('m1').sourceProvider,
        durationSeconds: 180,
        category: sampleMediaItem('m1').category,
        isCategoryManual: false,
        audioFormat: sampleMediaItem('m1').audioFormat,
        bitrateKbps: 320,
        filePath: '/music/m1.mp3',
        audioHash: hash,
        lastPositionSeconds: 0,
        createdAtEpochMs: 10,
      );
      final rig = PackageRig([], library: [item]);
      rig.files.files['/music/m1.mp3'] = [1, 2, 3];

      await rig.services.exporter.export(
        [item],
        directory: '/out',
        cancelToken: DownloadCancelToken(),
      );

      final (_, manifest, _) = rig.writer.writes.single;
      expect(manifest.tracks.single.audioHash, hash);

      final legacyJson = validManifestJson();
      firstTrackOf(legacyJson).remove('audioHash');
      expect(
        MusicPackageManifest.fromJson(legacyJson).tracks.single.audioHash,
        isNull,
      );

      final invalidJson = validManifestJson();
      firstTrackOf(invalidJson)['audioHash'] = 'curto';
      expect(
        () => MusicPackageManifest.fromJson(invalidJson),
        throwsA(isA<ArgyInvalidInputError>()),
      );
    },
  );

  test(
    'inspect reconhece duplicata por audioHash antes da heurística',
    () async {
      final hash = '1' * 64;
      final existing = MediaItem(
        id: 'lib-1',
        title: 'Título Diferente',
        author: 'Outro',
        sourceUrl: '',
        sourceProvider: sampleMediaItem('lib-1').sourceProvider,
        durationSeconds: 999,
        category: sampleMediaItem('lib-1').category,
        isCategoryManual: false,
        audioFormat: sampleMediaItem('lib-1').audioFormat,
        bitrateKbps: 320,
        filePath: '/music/lib-1.mp3',
        audioHash: hash,
        lastPositionSeconds: 0,
        createdAtEpochMs: 1,
      );
      final rig = PackageRig(
        [
          PackageTrack(
            id: 'pkg-1',
            title: 'Nome Novo',
            author: 'Alguém',
            category: existing.category,
            isCategoryManual: false,
            sourceProvider: existing.sourceProvider,
            sourceUrl: '',
            durationSeconds: 120,
            audioFormat: existing.audioFormat,
            bitrateKbps: 320,
            audioEntry: 'audio/pkg-1.mp3',
            audioHash: hash,
            createdAtEpochMs: 2,
          ),
        ],
        library: [existing],
      );

      final preview = await rig.services.importer.inspect('/cache/p.zip');
      expect(preview.tracks.single.alreadyInLibrary, isTrue);
    },
  );

  test(
    'import pula duplicata na biblioteca e dentro do próprio pacote',
    () async {
      final hashLib = '2' * 64;
      final hashBatch = '3' * 64;
      final existing = MediaItem(
        id: 'lib-1',
        title: 'Já Salva',
        author: 'Autor',
        sourceUrl: 'https://youtu.be/x',
        sourceProvider: sampleMediaItem('lib-1').sourceProvider,
        durationSeconds: 200,
        category: sampleMediaItem('lib-1').category,
        isCategoryManual: false,
        audioFormat: sampleMediaItem('lib-1').audioFormat,
        bitrateKbps: 320,
        filePath: '/music/lib-1.mp3',
        audioHash: hashLib,
        lastPositionSeconds: 0,
        createdAtEpochMs: 1,
      );
      final rig = PackageRig(
        [
          packageTrack('dup-lib', title: 'Cópia da Biblioteca'),
          packageTrack('nova-1', title: 'Inédita'),
          packageTrack('dup-batch', title: 'Repetida no Zip'),
        ],
        library: [existing],
      );

      rig.tools.onComputeAudioHash = (path) {
        if (path.contains('Biblioteca')) {
          rig.tools.audioHashesByPath[path] = hashLib;
        } else {
          rig.tools.audioHashesByPath[path] = hashBatch;
        }
      };

      final preview = await rig.services.importer.inspect('/cache/p.zip');
      final result = await rig.services.importer.import(preview, {
        'dup-lib',
        'nova-1',
        'dup-batch',
      }, cancelToken: DownloadCancelToken());

      expect(result.importedCount, 1);
      expect(result.failures, isEmpty);
      expect(result.skippedDuplicates.map((d) => (d.title, d.existingTitle)), [
        ('Cópia da Biblioteca', 'Já Salva'),
        ('Repetida no Zip', 'Inédita'),
      ]);
      expect(rig.library.items.map((i) => i.title), ['Já Salva', 'Inédita']);
      expect(
        rig.files.files.keys.where((p) => p.contains('.argy-import-')),
        isEmpty,
      );
    },
  );
}
