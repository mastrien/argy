import 'dart:io';

/// Jar com escopo de domínio, como o `cookie_store` do Desktop: um cookie só
/// segue para o host que o definiu (ou subdomínios, quando traz `Domain`).
final class DriveCookieJar {
  final List<({String domain, Cookie cookie})> _entries = [];

  void store(String responseHost, Cookie cookie) {
    final domain = _normalizedDomain(cookie.domain) ?? responseHost;
    if (!_covers(domain, responseHost)) return;
    _entries.removeWhere(
      (entry) => entry.domain == domain && entry.cookie.name == cookie.name,
    );
    _entries.add((domain: domain, cookie: cookie));
  }

  List<Cookie> cookiesFor(String host) => [
    for (final entry in _entries)
      if (_covers(entry.domain, host)) entry.cookie,
  ];

  void clear() => _entries.clear();

  String? _normalizedDomain(String? raw) {
    final trimmed = raw?.trim().toLowerCase() ?? '';
    if (trimmed.isEmpty) return null;
    return trimmed.startsWith('.') ? trimmed.substring(1) : trimmed;
  }

  bool _covers(String domain, String host) =>
      host == domain || host.endsWith('.$domain');
}
