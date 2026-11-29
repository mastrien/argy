import 'package:argy/domain/media/media_cover_source.dart';
import 'package:argy/domain/playback/playback_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('posição de reprodução fica entre zero e a duração', () {
    expect(clampPlaybackPosition(-5, 100), 0);
    expect(clampPlaybackPosition(42, 100), 42);
    expect(clampPlaybackPosition(130, 100), 100);
    expect(clampPlaybackPosition(double.nan, 100), 0);
    expect(clampPlaybackPosition(10, 0), 0);
    expect(clampPlaybackPosition(10, double.infinity), 0);
  });

  test('formata minutos, horas e valores inválidos', () {
    expect(formatDurationTimestamp(0), '00:00');
    expect(formatDurationTimestamp(65.9), '01:05');
    expect(formatDurationTimestamp(3661), '1:01:01');
    expect(formatDurationTimestamp(double.nan), '00:00');
  });

  test('porcentagem de progresso é arredondada e limitada', () {
    expect(clampProgressPercentage(-3), 0);
    expect(clampProgressPercentage(49.5), 50);
    expect(clampProgressPercentage(140), 100);
    expect(clampProgressPercentage(double.nan), 0);
  });

  test('capa distingue URL, arquivo local e ausência', () {
    expect(resolveMediaCoverSource(null), isNull);
    expect(resolveMediaCoverSource('   '), isNull);
    expect(
      resolveMediaCoverSource('https://img.example/capa.jpg'),
      isA<NetworkCoverSource>(),
    );
    expect(
      resolveMediaCoverSource('http://img.example/capa.jpg'),
      isA<NetworkCoverSource>(),
    );
    expect(
      resolveMediaCoverSource('/data/covers/abc.jpg'),
      isA<LocalFileCoverSource>(),
    );
  });
}
