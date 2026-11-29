import 'package:argy/domain/downloads/audio_output_path.dart';
import 'package:argy/domain/downloads/media_tool_arguments.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:flutter_test/flutter_test.dart';

AudioConversionSpec _spec(
  AudioOutputFormat format, {
  String? cover,
  int bitrate = 320,
}) => AudioConversionSpec(
  inputVideoPath: '/tmp/in.mp4',
  outputAudioPath: '/music/out.${format.name}',
  coverJpgPath: cover,
  title: 'Minha Faixa',
  author: 'Autor',
  audioFormat: format,
  bitrateKbps: bitrate,
);

bool _hasPair(List<String> args, String a, String b) {
  for (var i = 0; i < args.length - 1; i++) {
    if (args[i] == a && args[i + 1] == b) return true;
  }
  return false;
}

void main() {
  test('o YouTube baixa só o áudio, nunca o vídeo em separado', () {
    final arguments = buildYtDlpTempVideoDownloadArguments('url', 'saida');
    final format = arguments[arguments.indexOf('-f') + 1];

    expect(format, 'ba/b');
    expect(format, isNot(contains('bv')));
  });

  test('MP3 usa libmp3lame no bitrate pedido, com título e autor', () {
    final args = buildFfmpegAudioConversionArguments(
      _spec(AudioOutputFormat.mp3, bitrate: 192),
    );

    expect(_hasPair(args, '-c:a', 'libmp3lame'), isTrue);
    expect(_hasPair(args, '-b:a', '192k'), isTrue);
    expect(args, contains('title=Minha Faixa'));
    expect(args, contains('artist=Autor'));
    expect(args, contains('-vn'));
    expect(args.last, '/music/out.mp3');
  });

  test('FLAC é sem perdas e não leva bitrate', () {
    final args = buildFfmpegAudioConversionArguments(
      _spec(AudioOutputFormat.flac),
    );

    expect(_hasPair(args, '-c:a', 'flac'), isTrue);
    expect(args, isNot(contains('-b:a')));
  });

  test('M4A usa aac e OPUS usa libopus', () {
    expect(
      _hasPair(
        buildFfmpegAudioConversionArguments(_spec(AudioOutputFormat.m4a)),
        '-c:a',
        'aac',
      ),
      isTrue,
    );
    expect(
      _hasPair(
        buildFfmpegAudioConversionArguments(_spec(AudioOutputFormat.opus)),
        '-c:a',
        'libopus',
      ),
      isTrue,
    );
  });

  test('capa é embutida como attached_pic, exceto em OPUS', () {
    final mp3 = buildFfmpegAudioConversionArguments(
      _spec(AudioOutputFormat.mp3, cover: '/tmp/cover.jpg'),
    );
    final opus = buildFfmpegAudioConversionArguments(
      _spec(AudioOutputFormat.opus, cover: '/tmp/cover.jpg'),
    );

    expect(_hasPair(mp3, '-i', '/tmp/cover.jpg'), isTrue);
    expect(_hasPair(mp3, '-disposition:v', 'attached_pic'), isTrue);
    expect(_hasPair(mp3, '-id3v2_version', '3'), isTrue);
    expect(mp3, isNot(contains('-vn')));
    expect(opus, isNot(contains('/tmp/cover.jpg')));
    expect(opus, contains('-vn'));
  });

  test('quadro de capa é extraído em 00:00:01', () {
    final args = buildFfmpegFrameCoverArguments('/v.mp4', '/c.jpg');

    expect(_hasPair(args, '-ss', '00:00:01'), isTrue);
    expect(_hasPair(args, '-frames:v', '1'), isTrue);
    expect(args.last, '/c.jpg');
  });

  test('yt-dlp baixa sem playlist e converte a miniatura para jpg', () {
    final args = buildYtDlpTempVideoDownloadArguments(
      'https://youtu.be/x',
      '/s/t.%(ext)s',
    );

    expect(args, contains('--no-playlist'));
    expect(args, contains('--write-thumbnail'));
    expect(_hasPair(args, '--convert-thumbnails', 'jpg'), isTrue);
    expect(_hasPair(args, '-o', '/s/t.%(ext)s'), isTrue);
    expect(args.last, 'https://youtu.be/x');
  });

  test('sondagem de playlist usa --flat-playlist e ffprobe pede json', () {
    expect(
      buildYtDlpPlaylistProbeArguments('https://youtube.com/playlist?list=1'),
      containsAll(['--dump-single-json', '--flat-playlist']),
    );
    expect(
      _hasPair(buildFfprobeInspectArguments('/v.mp4'), '-of', 'json'),
      isTrue,
    );
  });

  test('nome de saída é saneado e leva o id da mídia', () {
    expect(
      buildAudioOutputPath(
        outputDirectory: '/music/Argy/',
        title: 'A/B: "Faixa" é boa?',
        mediaId: 'media-1',
        format: AudioOutputFormat.opus,
      ),
      '/music/Argy/A_B_ _Faixa_ é boa__media-1.opus',
    );
    expect(sanitizeAudioFileName('   '), 'argy_audio');
    expect(sanitizeAudioFileName('x' * 200), hasLength(80));
    expect(titleFromVideoFileName('Aula 1.MP4'), 'Aula 1');
    expect(titleFromVideoFileName('sem extensão'), 'sem extensão');
  });
}
