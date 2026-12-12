import 'dart:convert';

import 'package:argy/domain/argy_error.dart';
import 'package:argy/domain/sync/sync_pairing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_sync_ports.dart';

String _qr(Map<String, Object?> changes) => jsonEncode({
  'argy': 1,
  'name': 'PC',
  'urls': ['http://192.168.0.10:7420'],
  'token': 'ab' * 32,
  ...changes,
});

void main() {
  final refused = throwsA(isA<ArgyInvalidInputError>());

  test('lê o código que o desktop desenha', () {
    final pairing = parseSyncPairing(sampleSyncQr);

    expect(pairing.name, 'PC da sala');
    expect(pairing.urls.map((url) => '$url'), [
      'http://172.20.0.1:7420',
      'http://192.168.0.10:7420',
    ]);
    expect(pairing.token, hasLength(64));
    expect(pairing.serverId, isNull);
  });

  test('só aceita endereços de rede privada sem nada além de host e porta', () {
    for (final url in [
      'http://8.8.8.8:7420',
      // Formas que o resolvedor leria como outro endereço, inclusive público.
      'http://010.0.0.1:7420',
      'http://172.016.0.1:7420',
      'http://192.168.000.10:7420',
      'http://10.+1.0x2.3:7420',
      'http://10.0.0.256:7420',
      'http://10.0.1:7420',
      'http://172.32.0.1:7420',
      'http://192.169.0.1:7420',
      'http://127.0.0.1:7420',
      'http://exemplo.com:7420',
      'https://192.168.0.10:7420',
      'http://usuario@192.168.0.10:7420',
      'http://192.168.0.10:7420/caminho',
      'http://192.168.0.10:7420?x=1',
      'http://192.168.0.10',
    ]) {
      expect(
        () => parseSyncPairing(
          _qr({
            'urls': [url],
          }),
        ),
        refused,
        reason: url,
      );
    }
    for (final url in ['http://10.0.2.2:1', 'http://172.16.0.1:65535']) {
      expect(
        parseSyncPairing(
          _qr({
            'urls': [url],
          }),
        ).urls,
        hasLength(1),
      );
    }
    final mixed = parseSyncPairing(
      _qr({
        'urls': ['http://8.8.8.8:1', 7, 'http://10.0.0.1:1'],
      }),
    );
    expect(mixed.urls.single.host, '10.0.0.1');
  });

  test('recusa o que não é um código do Argy', () {
    for (final text in [
      'https://youtu.be/x',
      '{}',
      '[1]',
      _qr({'argy': 2}),
    ]) {
      expect(() => parseSyncPairing(text), refused, reason: text);
    }
    for (final token in ['', 'curto', '${'ab' * 32}\r\nX: 1', 'zz' * 32]) {
      expect(() => parseSyncPairing(_qr({'token': token})), refused);
    }
  });

  test('o nome vem limpo e limitado', () {
    expect(parseSyncPairing(_qr({'name': ' \n '})).name, 'Computador');
    expect(parseSyncPairing(_qr({'name': 'a\nb'})).name, 'a b');
    expect(parseSyncPairing(_qr({'name': 'x' * 300})).name, hasLength(100));
  });

  test('o endereço que funcionou fica primeiro e sobrevive à gravação', () {
    final pairing = parseSyncPairing(sampleSyncQr);

    final connected = pairing.connectedTo(pairing.urls.last, serverId: 'pc-1');
    final restored = parseSyncPairing(jsonEncode(connected.toJson()));

    expect(restored.urls.first.host, '192.168.0.10');
    expect(restored.urls, hasLength(2));
    expect(restored.serverId, 'pc-1');
  });
}
