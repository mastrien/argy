import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/package/music_package_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/package_test_data.dart';

void expectInvalid(Object? json, [Object? message]) => expect(
  () => MusicPackageManifest.fromJson(json),
  throwsA(
    isA<ArgyInvalidInputError>().having(
      (error) => error.message,
      'message',
      message ?? isNotEmpty,
    ),
  ),
);

void main() {
  test('o que se grava volta igual', () {
    final original = packageManifest([
      packageTrack('a', hasCover: true, isCategoryManual: true),
      packageTrack('b', format: AudioOutputFormat.opus, sourceUrl: 'https://x'),
    ]);

    final read = MusicPackageManifest.fromJson(original.toJson());

    expect(read.toJson(), original.toJson());
    expect(read.tracks[0].coverEntry, 'covers/a.jpg');
    expect(read.tracks[0].isCategoryManual, isTrue);
    expect(read.tracks[1].coverEntry, isNull);
  });

  test('recusa o que não é pacote do Argy ou é de uma versão mais nova', () {
    expectInvalid(null);
    expectInvalid([]);
    expectInvalid({
      'format': 'outro',
      'formatVersion': 1,
    }, contains('não é um'));
    expectInvalid({
      ...validManifestJson(),
      'formatVersion': 2,
    }, contains('mais nova'));
    expectInvalid({...validManifestJson(), 'formatVersion': 0});
    expectInvalid({...validManifestJson(), 'tracks': 'x'});
    expectInvalid({...validManifestJson(), 'appVersion': 3});
  });

  test('limita a quantidade de faixas', () {
    final track = firstTrackOf(validManifestJson());
    final many = {
      ...validManifestJson(),
      'tracks': [
        for (var i = 0; i <= maxPackageTracks; i++)
          {...track, 'id': '$i', 'audioEntry': 'audio/$i.mp3'},
      ],
    };

    expectInvalid(many, contains('faixas demais'));
  });

  group('nomes de arquivo dentro do zip', () {
    void entry(String key, String value) {
      final json = validManifestJson();
      firstTrackOf(json)[key] = value;
      expectInvalid(json, contains('Nome de arquivo inválido'));
    }

    test('só caminhos simples e conhecidos', () {
      for (final name in [
        '../a.mp3',
        'audio/../a.mp3',
        '/audio/a.mp3',
        'audio/a/b.mp3',
        'audio\\a.mp3',
        'C:/audio/a.mp3',
        'audio/a.mp3 ',
        'audio/.mp3',
        'audio/a.exe',
        'audio/a.MP3',
        'manifest.json',
        'covers/a.mp3',
        '',
      ]) {
        entry('audioEntry', name);
      }
    });

    test('a capa só aceita imagens', () {
      for (final name in ['covers/a.mp3', '../covers/a.jpg', 'audio/a.jpg']) {
        entry('coverEntry', name);
      }
    });

    test('a extensão precisa ser a do formato declarado', () {
      final json = validManifestJson();
      firstTrackOf(json)['audioFormat'] = 'flac';
      expectInvalid(json, contains('diz ser flac'));
    });
  });

  group('campos', () {
    void field(String key, Object? value, [Object? message]) {
      final json = validManifestJson();
      firstTrackOf(json)[key] = value;
      expectInvalid(json, message);
    }

    test('textos: título obrigatório e tamanhos limitados', () {
      field('title', '   ', contains('vazio'));
      field('title', null);
      field('title', 'x' * (maxPackageTextLength + 1), contains('longo'));
      field('author', 'y' * (maxPackageTextLength + 1));
      field('sourceUrl', 'z' * 2001);
    });

    test('números, enums e origem', () {
      field('bitrateKbps', 999);
      field('bitrateKbps', '192');
      field('durationSeconds', -1);
      field('durationSeconds', 8 * 24 * 3600);
      field('category', 'jazz');
      field('audioFormat', 'wav');
      field('sourceProvider', 'spotify', contains('origem'));
    });

    test('caracteres de controle viram espaço e as pontas são aparadas', () {
      final json = validManifestJson();
      firstTrackOf(json)['title'] = '  Um\nTítulo\u0000 ';

      final track = MusicPackageManifest.fromJson(json).tracks.single;

      expect(track.title, 'Um Título');
    });
  });

  test('não aceita ids nem arquivos repetidos', () {
    final first = firstTrackOf(validManifestJson());
    final sameId = {
      ...validManifestJson(),
      'tracks': [
        first,
        {...first, 'audioEntry': 'audio/b.mp3'},
      ],
    };
    final sameFile = {
      ...validManifestJson(),
      'tracks': [
        first,
        {...first, 'id': 'b'},
      ],
    };

    expectInvalid(sameId, contains('repete'));
    expectInvalid(sameFile, contains('repete'));
  });

  test('o arquivo temporário da importação é escondido e na mesma pasta', () {
    expect(
      importTempPathFor('/music/Argy/Faixa_m1.mp3'),
      '/music/Argy/.argy-import-Faixa_m1.mp3',
    );
  });
}
