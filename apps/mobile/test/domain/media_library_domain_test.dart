import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/media/audio_output_format.dart';
import 'package:argy/domain/media/media_category.dart';
import 'package:argy/domain/media/media_duration_label.dart';
import 'package:argy/domain/media/media_source_provider.dart';
import 'package:argy/domain/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('classifyMediaCategoryByDuration separa 1200 s de 1201 s', () {
    expect(classifyMediaCategoryByDuration(0), MediaCategory.music);
    expect(classifyMediaCategoryByDuration(1199), MediaCategory.music);
    expect(classifyMediaCategoryByDuration(1200), MediaCategory.music);
    expect(classifyMediaCategoryByDuration(1201), MediaCategory.podcast);
  });

  test('valores gravados inválidos são rejeitados', () {
    expect(MediaCategory.parseStoredValue('podcast'), MediaCategory.podcast);
    expect(() => MediaCategory.parseStoredValue('x'), throwsFormatException);
    expect(
      () => AudioOutputFormat.parseStoredValue('wav'),
      throwsFormatException,
    );
    expect(
      MediaSourceProvider.parseStoredValue('google-drive'),
      MediaSourceProvider.googleDrive,
    );
    expect(
      () => MediaSourceProvider.parseStoredValue('vimeo'),
      throwsFormatException,
    );
  });

  test('os quatro formatos existem e só FLAC dispensa bitrate', () {
    expect(AudioOutputFormat.values.map((f) => f.name), [
      'mp3',
      'm4a',
      'opus',
      'flac',
    ]);
    expect(AudioOutputFormat.values.where((f) => !f.supportsBitrateSelection), [
      AudioOutputFormat.flac,
    ]);
  });

  test('bitrate aceita só os cinco valores permitidos', () {
    expect(allowedAudioBitratesKbps, [128, 160, 192, 256, 320]);
    for (final valid in allowedAudioBitratesKbps) {
      expect(validateAudioBitrateKbps(valid), valid);
    }
    for (final invalid in [0, 127, 129, 321]) {
      expect(
        () => validateAudioBitrateKbps(invalid),
        throwsA(isA<ArgyInvalidInputError>()),
      );
    }
  });

  test('validateAppSettings apara a pasta e rejeita vazia', () {
    final valid = validateAppSettings(
      const AppSettings.initial().copyWith(outputDirectory: ' /a '),
    );

    expect(valid.outputDirectory, '/a');
    expect(
      () => validateAppSettings(
        const AppSettings.initial().copyWith(outputDirectory: ''),
      ),
      throwsA(isA<ArgyInvalidInputError>()),
    );
  });

  test('formatMediaDurationLabel usa m:ss e h:mm:ss', () {
    expect(formatMediaDurationLabel(5), '0:05');
    expect(formatMediaDurationLabel(605), '10:05');
    expect(formatMediaDurationLabel(3725), '1:02:05');
    expect(formatMediaDurationLabel(-3), '0:00');
  });
}
