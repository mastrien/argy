import '../appearance/argy_accent_color.dart';
import '../argy_error.dart';
import '../media/audio_output_format.dart';

const String defaultAndroidOutputDirectory = '/storage/emulated/0/Music/Argy';

final class AppSettings {
  const AppSettings({
    required this.outputDirectory,
    required this.defaultAudioFormat,
    required this.defaultBitrateKbps,
    required this.accentColor,
  });

  const AppSettings.initial()
    : outputDirectory = defaultAndroidOutputDirectory,
      defaultAudioFormat = AudioOutputFormat.mp3,
      defaultBitrateKbps = 320,
      accentColor = ArgyAccentColor.pink;

  final String outputDirectory;
  final AudioOutputFormat defaultAudioFormat;
  final int defaultBitrateKbps;
  final ArgyAccentColor accentColor;

  AppSettings copyWith({
    String? outputDirectory,
    AudioOutputFormat? defaultAudioFormat,
    int? defaultBitrateKbps,
    ArgyAccentColor? accentColor,
  }) => AppSettings(
    outputDirectory: outputDirectory ?? this.outputDirectory,
    defaultAudioFormat: defaultAudioFormat ?? this.defaultAudioFormat,
    defaultBitrateKbps: defaultBitrateKbps ?? this.defaultBitrateKbps,
    accentColor: accentColor ?? this.accentColor,
  );

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.outputDirectory == outputDirectory &&
      other.defaultAudioFormat == defaultAudioFormat &&
      other.defaultBitrateKbps == defaultBitrateKbps &&
      other.accentColor == accentColor;

  @override
  int get hashCode => Object.hash(
    outputDirectory,
    defaultAudioFormat,
    defaultBitrateKbps,
    accentColor,
  );
}

AppSettings validateAppSettings(AppSettings settings) {
  final directory = settings.outputDirectory.trim();
  if (directory.isEmpty) {
    throw const ArgyInvalidInputError('A pasta de saída não pode estar vazia.');
  }
  validateAudioBitrateKbps(settings.defaultBitrateKbps);
  return settings.copyWith(outputDirectory: directory);
}
