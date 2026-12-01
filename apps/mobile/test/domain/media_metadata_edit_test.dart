import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_metadata_edit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('apara as pontas e transforma quebras de linha em espaço', () {
    final edit = MediaMetadataEdit(
      title: '  Um\r\n título\tcom quebras ',
      author: '   ',
    );

    expect(edit.title, 'Um  título com quebras');
    expect(edit.author, isEmpty);
  });

  test('título vazio é recusado', () {
    expect(
      () => MediaMetadataEdit(title: ' \n ', author: 'A'),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });

  test('em podcast o autor se chama Coleção', () {
    expect(authorFieldLabel(MediaCategory.music), 'Autor');
    expect(authorFieldLabel(MediaCategory.podcast), 'Coleção');
  });

  test('o temporário fica escondido, na mesma pasta e com a extensão', () {
    expect(
      retagTempPathFor('/storage/Music/Argy/Faixa 1_m.opus'),
      '/storage/Music/Argy/.argy-retag-Faixa 1_m.opus',
    );
    expect(retagTempPathFor('solta.mp3'), '.argy-retag-solta.mp3');
  });

  group('argumentos do ffmpeg para regravar as tags', () {
    List<String> arguments(AudioOutputFormat format) =>
        buildFfmpegTagRewriteArguments(
          AudioTagRewriteSpec(
            inputAudioPath: '/in.x',
            outputAudioPath: '/out.x',
            title: 'T = "1"',
            author: '',
            audioFormat: format,
          ),
        );

    test('copiam tudo sem reconverter', () {
      for (final format in AudioOutputFormat.values) {
        final built = arguments(format);

        expect(built.take(11), [
          '-y',
          '-i',
          '/in.x',
          '-map',
          '0:a',
          '-map',
          '0:v?',
          '-map_metadata',
          '0',
          '-c',
          'copy',
        ], reason: format.name);
        expect(built.last, '/out.x');
        expect(built.where((a) => a.startsWith('-c:')), isEmpty);
      }
    });

    // Conferido com ffmpeg real: no OPUS, a tag só global mantém a antiga.
    test('gravam cada tag no arquivo e na faixa de áudio', () {
      for (final format in AudioOutputFormat.values) {
        final built = arguments(format);
        for (final tag in ['title=T = "1"', 'artist=']) {
          for (final flag in ['-metadata', '-metadata:s:a:0']) {
            final at = [
              for (var i = 1; i < built.length; i++)
                if (built[i] == tag && built[i - 1] == flag) i,
            ];
            expect(at, hasLength(1), reason: '${format.name} $flag $tag');
          }
        }
      }
    });

    test('só o MP3 pede ID3v2.3', () {
      for (final format in AudioOutputFormat.values) {
        expect(
          arguments(format).contains('-id3v2_version'),
          format == AudioOutputFormat.mp3,
          reason: format.name,
        );
      }
    });
  });
}
