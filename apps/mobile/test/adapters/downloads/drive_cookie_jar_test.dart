import 'dart:io';

import 'package:argy/adapters/downloads/drive_cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';

Cookie _cookie(String name, {String? domain}) =>
    Cookie(name, 'v')..domain = domain;

void main() {
  test('cookie sem Domain vai só para o host que o definiu', () {
    final jar = DriveCookieJar()..store('drive.google.com', _cookie('a'));

    expect(jar.cookiesFor('drive.google.com').map((c) => c.name), ['a']);
    expect(jar.cookiesFor('drive.usercontent.google.com'), isEmpty);
    expect(jar.cookiesFor('evil.example'), isEmpty);
  });

  test(
    'cookie com Domain vai para o domínio e subdomínios, não para vizinhos',
    () {
      final jar = DriveCookieJar()
        ..store('drive.google.com', _cookie('s', domain: '.google.com'));

      expect(jar.cookiesFor('drive.usercontent.google.com'), hasLength(1));
      expect(jar.cookiesFor('google.com'), hasLength(1));
      expect(jar.cookiesFor('notgoogle.com'), isEmpty);
      expect(jar.cookiesFor('google.com.evil.example'), isEmpty);
    },
  );

  test('host não pode definir cookie para domínio que não o contém', () {
    final jar = DriveCookieJar()
      ..store('evil.example', _cookie('x', domain: 'google.com'));

    expect(jar.cookiesFor('google.com'), isEmpty);
    expect(jar.cookiesFor('evil.example'), isEmpty);
  });

  test('mesmo nome e domínio substitui; clear esvazia', () {
    final jar = DriveCookieJar()
      ..store('a.example', Cookie('k', '1'))
      ..store('a.example', Cookie('k', '2'));

    expect(jar.cookiesFor('a.example').single.value, '2');

    jar.clear();
    expect(jar.cookiesFor('a.example'), isEmpty);
  });
}
