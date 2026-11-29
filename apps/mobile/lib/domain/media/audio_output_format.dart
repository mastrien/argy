import '../argy_error.dart';

const List<int> allowedAudioBitratesKbps = [128, 160, 192, 256, 320];

enum AudioOutputFormat {
  mp3,
  m4a,
  opus,
  flac;

  // FLAC é sem perdas: o bitrate não se aplica e a UI desabilita o seletor.
  bool get supportsBitrateSelection => this != flac;

  static AudioOutputFormat parseStoredValue(String raw) {
    final format = values.asNameMap()[raw];
    if (format == null) {
      throw FormatException('Formato de áudio inválido no banco: $raw');
    }
    return format;
  }
}

int validateAudioBitrateKbps(int bitrateKbps) {
  if (allowedAudioBitratesKbps.contains(bitrateKbps)) return bitrateKbps;
  throw ArgyInvalidInputError(
    'Bitrate não suportado: $bitrateKbps kbps. '
    'Use 128, 160, 192, 256 ou 320.',
  );
}
