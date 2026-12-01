import 'dart:async';

import 'package:argy/components/packages/music_packages_controller.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:argy/services/download_cancel_token.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_music_package_ports.dart';
import '../../support/in_memory_library_ports.dart';
import '../../support/package_rig.dart';
import '../../support/package_test_data.dart';

MusicPackagesController _controller(PackageRig rig) => MusicPackagesController(
  packages: rig.services,
  library: rig.library,
  settings: rig.settings,
);

void main() {
  group('exportar', () {
    test('cria o pacote em Pacotes, na ordem escolhida, e informa', () async {
      final rig = PackageRig(
        [],
        library: [sampleMediaItem('a'), sampleMediaItem('b')],
      );
      rig.files.files['/music/a.mp3'] = [1];
      rig.files.files['/music/b.mp3'] = [1];
      final controller = _controller(rig);

      await controller.exportTracks(['b', 'a']);

      final (zip, manifest, _) = rig.writer.writes.single;
      expect(zip, startsWith('/music/Argy/Pacotes/argy-pacote-'));
      expect(manifest.tracks.map((t) => t.id), ['b', 'a']);
      expect(controller.isBusy, isFalse);
      expect(controller.outcome?.kind, PackagesOutcomeKind.success);
      expect(controller.outcome?.title, 'Pacote criado com 2 faixas');
      expect(controller.outcome?.lines.first, endsWith('.zip'));
    });

    test('faixa sem arquivo vira aviso e continua o resto', () async {
      final rig = PackageRig(
        [],
        library: [
          sampleMediaItem('a'),
          sampleMediaItem('b', title: 'Perdida'),
        ],
      );
      rig.files.files['/music/a.mp3'] = [1];
      final controller = _controller(rig);

      await controller.exportTracks(['a', 'b']);

      expect(controller.outcome?.kind, PackagesOutcomeKind.warning);
      expect(controller.outcome?.title, 'Pacote criado com 1 faixa');
      expect(
        controller.outcome?.lines.last,
        contains('"Perdida" ficou de fora'),
      );
    });

    test('pasta de saída com barra final não duplica a barra', () async {
      final rig = PackageRig([], library: [sampleMediaItem('a')]);
      rig.settings.stored = rig.settings.stored.copyWith(
        outputDirectory: '/sd/Musicas/',
      );
      rig.files.files['/music/a.mp3'] = [1];

      await _controller(rig).exportTracks(['a']);

      expect(rig.writer.writes.single.$1, startsWith('/sd/Musicas/Pacotes/'));
    });

    test('erro vira mensagem, e o controller volta a ficar livre', () async {
      final rig = PackageRig([], library: [sampleMediaItem('a')]);
      rig.files.files['/music/a.mp3'] = [1];
      rig.writer.error = const ArgyPersistenceError('disco cheio');
      final controller = _controller(rig);

      await controller.exportTracks(['a']);

      expect(controller.isBusy, isFalse);
      expect(controller.outcome?.kind, PackagesOutcomeKind.error);
      expect(controller.outcome?.lines, ['disco cheio']);
    });

    test('erro inesperado também libera a tela', () async {
      final rig = PackageRig([], library: [sampleMediaItem('a')]);
      rig.files.files['/music/a.mp3'] = [1];
      rig.writer.error = StateError('boom');
      final controller = _controller(rig);

      await controller.exportTracks(['a']);

      expect(controller.isBusy, isFalse);
      expect(controller.outcome?.kind, PackagesOutcomeKind.error);
      expect(controller.outcome?.lines.single, contains('boom'));
    });

    test('cancelar mostra aviso, não erro', () async {
      final rig = PackageRig([], library: [sampleMediaItem('a')]);
      rig.files.files['/music/a.mp3'] = [1];
      rig.writer.error = const DownloadCancelled('cancelado');
      final controller = _controller(rig);

      await controller.exportTracks(['a']);

      expect(controller.outcome?.kind, PackagesOutcomeKind.warning);
      expect(controller.outcome?.title, 'Exportação cancelada');
    });

    test(
      'fica ocupado durante a exportação e cancel() chega ao serviço',
      () async {
        final rig = PackageRig([], library: [sampleMediaItem('a')]);
        rig.files.files['/music/a.mp3'] = [1];
        final gate = Completer<void>();
        rig.writer.gate = gate;
        final controller = _controller(rig);

        final pending = controller.exportTracks(['a']);
        await Future<void>.delayed(Duration.zero);
        expect(controller.isBusy, isTrue);
        expect(controller.busyLabel, 'Exportando pacote…');
        controller.cancel();
        gate.complete();
        await pending;

        expect(rig.writer.sawCancelled, isTrue);
      },
    );
  });

  group('importar', () {
    PackageRig rigWith({bool picked = true}) {
      final rig = PackageRig([
        packageTrack('a', title: 'Primeira'),
        packageTrack('b', title: 'Segunda'),
      ]);
      if (picked) rig.picker.path = '/cache/pacote.zip';
      rig.files.files['/cache/pacote.zip'] = [1];
      return rig;
    }

    test('durante a leitura não se oferece cancelar', () async {
      final rig = rigWith();
      final gate = rig.reader.gate = Completer<void>();
      final controller = _controller(rig);

      final pending = controller.openPackageForImport();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isBusy, isTrue);
      expect(controller.canCancel, isFalse);
      gate.complete();
      await pending;
      expect(controller.canCancel, isFalse);
    });

    test('exportar e importar oferecem cancelar', () async {
      final rig = PackageRig([], library: [sampleMediaItem('a')]);
      rig.files.files['/music/a.mp3'] = [1];
      final gate = rig.writer.gate = Completer<void>();
      final controller = _controller(rig);

      final pending = controller.exportTracks(['a']);
      await Future<void>.delayed(Duration.zero);
      expect(controller.canCancel, isTrue);
      gate.complete();
      await pending;
    });

    test('desistir do seletor não muda nada', () async {
      final rig = rigWith(picked: false);
      final controller = _controller(rig);

      final preview = await controller.openPackageForImport();

      expect(preview, isNull);
      expect(controller.isBusy, isFalse);
      expect(controller.outcome, isNull);
    });

    test('pacote inválido mostra o motivo e apaga a cópia do cache', () async {
      final rig = rigWith();
      rig.reader.error = const ArgyInvalidInputError('não é um pacote');
      final controller = _controller(rig);

      final preview = await controller.openPackageForImport();

      expect(preview, isNull);
      expect(controller.outcome?.kind, PackagesOutcomeKind.error);
      expect(controller.outcome?.lines, ['não é um pacote']);
      expect(rig.files.files.containsKey('/cache/pacote.zip'), isFalse);
      expect(controller.isBusy, isFalse);
    });

    test('falha do seletor também é mostrada', () async {
      final rig = rigWith();
      rig.picker.error = const ArgyPersistenceError('sem acesso');
      final controller = _controller(rig);

      await controller.openPackageForImport();

      expect(controller.outcome?.lines, ['sem acesso']);
    });

    test(
      'importar só o que foi escolhido, informar e limpar o cache',
      () async {
        final rig = rigWith();
        final controller = _controller(rig);
        final preview = (await controller.openPackageForImport())!;

        await controller.importTracks(preview, {'b'});

        expect(rig.library.items.map((i) => i.title), ['Segunda']);
        expect(controller.outcome?.kind, PackagesOutcomeKind.success);
        expect(controller.outcome?.title, '1 faixa importada');
        expect(rig.contents.isClosed, isTrue);
        expect(rig.files.files.containsKey('/cache/pacote.zip'), isFalse);
        expect(controller.progress, isNull);
      },
    );

    test('faixa que falha aparece como aviso', () async {
      final rig = rigWith();
      rig.contents.failures['audio/a.mp3'] = corruptedEntry;
      final controller = _controller(rig);
      final preview = (await controller.openPackageForImport())!;

      await controller.importTracks(preview, {'a', 'b'});

      expect(controller.outcome?.kind, PackagesOutcomeKind.warning);
      expect(controller.outcome?.title, '1 faixa importada');
      expect(controller.outcome?.lines.single, contains('"Primeira"'));
    });

    test('cancelar a importação não deixa nada e avisa', () async {
      final rig = rigWith();
      final controller = _controller(rig);
      final preview = (await controller.openPackageForImport())!;
      final gate = rig.contents.gates['audio/b.mp3'] = Completer<void>();

      final pending = controller.importTracks(preview, {'a', 'b'});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      controller.cancel();
      gate.complete();
      await pending;

      expect(rig.library.items, isEmpty);
      expect(controller.outcome?.title, 'Importação cancelada');
      expect(controller.outcome?.kind, PackagesOutcomeKind.warning);
    });

    test('voltar da seleção descarta o pacote sem importar', () async {
      final rig = rigWith();
      final controller = _controller(rig);
      final preview = (await controller.openPackageForImport())!;

      await controller.discardPreview(preview);

      expect(rig.contents.isClosed, isTrue);
      expect(rig.files.files.containsKey('/cache/pacote.zip'), isFalse);
      expect(rig.library.items, isEmpty);
      expect(controller.outcome, isNull);
    });

    test('dismissOutcome limpa a mensagem', () async {
      final rig = rigWith();
      rig.reader.error = const ArgyInvalidInputError('x');
      final controller = _controller(rig);
      await controller.openPackageForImport();

      controller.dismissOutcome();

      expect(controller.outcome, isNull);
    });
  });
}
