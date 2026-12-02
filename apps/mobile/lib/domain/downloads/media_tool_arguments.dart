import '../media/audio_output_format.dart';

// Espelho de ffmpeg_args_builder.rs do Desktop; a execução (youtubedl-android)
// fica no lado nativo, aqui só os argumentos, testáveis sem Android.

class AudioConversionSpec {
  const AudioConversionSpec({
    required this.inputVideoPath,
    required this.outputAudioPath,
    required this.title,
    required this.author,
    required this.audioFormat,
    required this.bitrateKbps,
    this.coverJpgPath,
  });

  final String inputVideoPath;
  final String outputAudioPath;
  final String? coverJpgPath;
  final String title;
  final String author;
  final AudioOutputFormat audioFormat;
  final int bitrateKbps;
}

class AudioTagRewriteSpec {
  const AudioTagRewriteSpec({
    required this.inputAudioPath,
    required this.outputAudioPath,
    required this.title,
    required this.author,
    required this.audioFormat,
  });

  final String inputAudioPath;
  final String outputAudioPath;
  final String title;
  final String author;
  final AudioOutputFormat audioFormat;
}

/// Regrava só as tags: `-c copy` não reconverte o áudio nem a capa. Um valor
/// vazio remove a tag. Só áudio e capa são mapeados: a faixa de dados dos
/// capítulos faz o muxer do M4A recusar o arquivo (os capítulos em si seguem).
List<String> buildFfmpegTagRewriteArguments(AudioTagRewriteSpec spec) => [
  '-y',
  '-i',
  spec.inputAudioPath,
  '-map',
  '0:a',
  '-map',
  '0:v?',
  '-map_metadata',
  '0',
  '-c',
  'copy',
  if (spec.audioFormat == AudioOutputFormat.mp3) ...['-id3v2_version', '3'],
  // No Ogg (OPUS) a tag mora na faixa: só a global deixaria o valor antigo.
  for (final tag in ['title=${spec.title}', 'artist=${spec.author}']) ...[
    '-metadata',
    tag,
    '-metadata:s:a:0',
    tag,
  ],
  spec.outputAudioPath,
];

List<String> buildYtDlpPlaylistProbeArguments(String url) => [
  '--dump-single-json',
  '--flat-playlist',
  url,
];

List<String> buildYtDlpTempVideoDownloadArguments(
  String url,
  String outputTemplate,
) => [
  '--no-playlist',
  '-f',
  // Só o áudio: baixar o vídeo gastaria dados e tempo para ser descartado.
  'ba/b',
  '--write-thumbnail',
  '--convert-thumbnails',
  'jpg',
  '-o',
  outputTemplate,
  url,
];

List<String> buildFfprobeInspectArguments(String videoPath) => [
  '-v',
  'error',
  '-show_entries',
  'format=duration:stream=codec_type',
  '-of',
  'json',
  videoPath,
];

List<String> buildFfmpegFrameCoverArguments(
  String videoPath,
  String coverJpgPath,
) => [
  '-y',
  '-ss',
  '00:00:01',
  '-i',
  videoPath,
  '-frames:v',
  '1',
  '-q:v',
  '2',
  coverJpgPath,
];

/// Calcula o SHA-256 só do stream de áudio decodificado/copiado, ignorando
/// cabeçalhos de container, tags (título/autor) e capa anexada.
List<String> buildFfmpegAudioStreamHashArguments(String audioPath) => [
  '-v',
  'error',
  '-i',
  audioPath,
  '-map',
  '0:a:0',
  '-c',
  'copy',
  '-f',
  'hash',
  '-',
];

// OPUS em Ogg não carrega imagem anexada de forma portável: sem capa no arquivo.
bool _embedsCover(AudioConversionSpec spec) =>
    spec.coverJpgPath != null && spec.audioFormat != AudioOutputFormat.opus;

List<String> buildFfmpegAudioConversionArguments(AudioConversionSpec spec) {
  final embedsCover = _embedsCover(spec);
  final arguments = ['-y', '-i', spec.inputVideoPath];
  if (embedsCover) {
    arguments.addAll([
      '-i',
      spec.coverJpgPath!,
      '-map',
      '0:a:0',
      '-map',
      '1:0',
      '-c:v',
      'mjpeg',
      '-disposition:v',
      'attached_pic',
    ]);
  } else {
    arguments.add('-vn');
  }
  arguments.addAll(_audioCodecArguments(spec, embedsCover));
  arguments.addAll([
    '-metadata',
    'title=${spec.title}',
    '-metadata',
    'artist=${spec.author}',
    spec.outputAudioPath,
  ]);
  return arguments;
}

List<String> _audioCodecArguments(AudioConversionSpec spec, bool embedsCover) {
  final bitrate = '${spec.bitrateKbps}k';
  return switch (spec.audioFormat) {
    AudioOutputFormat.mp3 => [
      '-c:a',
      'libmp3lame',
      '-b:a',
      bitrate,
      if (embedsCover) ...['-id3v2_version', '3'],
    ],
    AudioOutputFormat.m4a => ['-c:a', 'aac', '-b:a', bitrate],
    AudioOutputFormat.opus => ['-c:a', 'libopus', '-b:a', bitrate],
    // FLAC é sem perdas: bitrate não se aplica.
    AudioOutputFormat.flac => ['-c:a', 'flac'],
  };
}
