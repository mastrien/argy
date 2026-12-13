import 'dart:io';

import 'package:argy/adapters/downloads/local_download_workspace.dart';
import 'package:argy/domain/argy_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late LocalDownloadWorkspace workspace;

  setUp(() {
    root = Directory.systemTemp.createTempSync('argy-workspace-');
    workspace = LocalDownloadWorkspace(
      stagingRoot: '${root.path}/staging',
      coversRoot: '${root.path}/covers',
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('grava o stream, informa o tamanho e apaga o staging inteiro', () async {
    final path = '${workspace.stagingDirectoryFor('j1')}/drive_x.mp4';

    final written = await workspace.writeVideoStream(
      path,
      Stream.fromIterable([
        [1, 2, 3],
        [4, 5],
      ]),
    );

    expect(written, 5);
    expect(File(path).readAsBytesSync(), [1, 2, 3, 4, 5]);
    expect(await workspace.fileSizeBytes(path), 5);
    expect(await workspace.stagingDirectoryExists('j1'), isTrue);

    await workspace.deleteStagingDirectory('j1');

    expect(await workspace.stagingDirectoryExists('j1'), isFalse);
    expect(await workspace.fileSizeBytes(path), isNull);
    await workspace.deleteStagingDirectory('j1');
  });

  test(
    'capa copiada sobrevive à exclusão do staging e preserva a extensão',
    () async {
      final cover = '${workspace.stagingDirectoryFor('j1')}/temp.PNG';
      await workspace.writeVideoStream(cover, Stream.value([9, 9]));

      final persisted = await workspace.persistCover(cover, 'media-7');
      await workspace.deleteStagingDirectory('j1');

      expect(persisted, '${root.path}/covers/media-7.png');
      expect(File(persisted!).readAsBytesSync(), [9, 9]);
      expect(File(cover).existsSync(), isFalse);
    },
  );

  test(
    'extensão desconhecida vira jpg e capa inexistente devolve null',
    () async {
      final cover = '${workspace.stagingDirectoryFor('j2')}/frame.bin';
      await workspace.writeVideoStream(cover, Stream.value([1]));

      expect(
        await workspace.persistCover(cover, 'media-8'),
        '${root.path}/covers/media-8.jpg',
      );
      expect(
        await workspace.persistCover('${root.path}/nada.jpg', 'm'),
        isNull,
      );
    },
  );

  test('arquivo de texto: grava criando pastas, relê e apaga', () async {
    final path = '${workspace.stagingDirectoryFor('j3')}/marca.json';
    expect(await workspace.readTextFile(path), isNull);

    await workspace.writeTextFile(path, '{"título":"ação"}');

    expect(await workspace.readTextFile(path), '{"título":"ação"}');
    await workspace.deleteFile(path);
    expect(await workspace.readTextFile(path), isNull);
    await workspace.deleteFile(path);
  });

  test('texto ilegível vira null e escrita impossível, erro tipado', () async {
    final path = '${root.path}/binario';
    File(path).writeAsBytesSync([0xFF, 0xFE, 0x00, 0xC3]);

    expect(await workspace.readTextFile(path), isNull);
    await expectLater(
      workspace.writeTextFile('$path/dentro-de-arquivo.json', 'x'),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('stream que cai deixa o parcial no disco e append continua', () async {
    final path = '${workspace.stagingDirectoryFor('j4')}/v.mp4';
    Stream<List<int>> dropped() async* {
      yield [1, 2, 3];
      throw const HttpException('Connection closed while receiving data');
    }

    await expectLater(
      workspace.writeVideoStream(path, dropped()),
      throwsA(isA<ArgyNetworkError>()),
    );
    expect(File(path).readAsBytesSync(), [1, 2, 3]);

    final appended = await workspace.writeVideoStream(
      path,
      Stream.value([4, 5]),
      append: true,
    );

    expect(appended, 2);
    expect(File(path).readAsBytesSync(), [1, 2, 3, 4, 5]);
    await workspace.writeVideoStream(path, Stream.value([9]));
    expect(File(path).readAsBytesSync(), [9]);
  });

  test('falha no meio da gravação encerra com erro e para de ler', () async {
    final path = '${root.path}/v.mp4';
    // Um handle só de leitura faz a primeira escrita falhar de verdade.
    final failing = LocalDownloadWorkspace(
      stagingRoot: '${root.path}/staging',
      coversRoot: '${root.path}/covers',
      openOutput: (file, _) async {
        await file.create();
        return file.open();
      },
    );
    var served = 0;
    Stream<List<int>> body() async* {
      for (var i = 0; i < 100; i++) {
        served++;
        yield [i];
      }
    }

    await expectLater(
      failing
          .writeVideoStream(path, body())
          .timeout(const Duration(seconds: 5)),
      throwsA(isA<ArgyPersistenceError>()),
    );
    expect(served, lessThan(3));
  });

  test('destino impossível é erro de disco, não de rede', () async {
    final file = File('${root.path}/arquivo')..writeAsBytesSync([1]);

    await expectLater(
      workspace.writeVideoStream('${file.path}/v.mp4', Stream.value([1])),
      throwsA(isA<ArgyPersistenceError>()),
    );
  });

  test('falha de disco em pasta ou capa é erro tipado', () async {
    final file = File('${root.path}/arquivo')..writeAsBytesSync([1]);
    final blocked = LocalDownloadWorkspace(
      stagingRoot: '${root.path}/staging',
      coversRoot: '${file.path}/capas',
    );

    for (final attempt in [
      () => workspace.ensureDirectory('${file.path}/pasta'),
      () => blocked.persistCover(file.path, 'm1'),
    ]) {
      await expectLater(attempt(), throwsA(isA<ArgyPersistenceError>()));
    }
  });

  test('ensureDirectory cria a pasta de saída', () async {
    await workspace.ensureDirectory('${root.path}/Music/Argy');

    expect(Directory('${root.path}/Music/Argy').existsSync(), isTrue);
  });
}
