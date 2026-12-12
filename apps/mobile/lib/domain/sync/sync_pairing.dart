import 'dart:convert';

import '../argy_error.dart';

const int syncProtocolVersion = 1;
const int _maxAddresses = 8;
const int _maxNameLength = 100;

/// O que o QR do computador informa (docs/spec-sync.md, seção 2).
final class SyncPairing {
  const SyncPairing({
    required this.name,
    required this.urls,
    required this.token,
    this.serverId,
  });

  final String name;

  /// Endereços do computador na rede local; o que funcionou vem primeiro.
  final List<Uri> urls;
  final String token;

  /// Conhecido depois da primeira conexão.
  final String? serverId;

  SyncPairing connectedTo(Uri url, {required String serverId}) => SyncPairing(
    name: name,
    urls: [url, ...urls.where((other) => other != url)],
    token: token,
    serverId: serverId,
  );

  Map<String, Object?> toJson() => {
    'argy': syncProtocolVersion,
    'name': name,
    'urls': [for (final url in urls) url.toString()],
    'token': token,
    'serverId': serverId,
  };
}

/// Lê o QR (ou o pareamento guardado). Só aceita endereços de rede privada:
/// um código malicioso não pode mandar a biblioteca para a internet.
SyncPairing parseSyncPairing(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on FormatException {
    throw const ArgyInvalidInputError('Este QR não é do Argy.');
  }
  if (json
      case final Map<String, Object?> fields &&
          {
            'argy': final int version,
            'name': final String name,
            'urls': final List<Object?> urls,
            'token': final String token,
          }) {
    if (version != syncProtocolVersion) {
      throw const ArgyInvalidInputError(
        'O computador usa outra versão da sincronização. Atualize o Argy.',
      );
    }
    final serverId = fields['serverId'];
    return SyncPairing(
      name: _cleanName(name),
      urls: _lanUrls(urls),
      token: _checkedToken(token),
      serverId: serverId is String ? serverId : null,
    );
  }
  throw const ArgyInvalidInputError('Este QR não é do Argy.');
}

String _cleanName(String name) {
  final clean = name.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
  if (clean.isEmpty) return 'Computador';
  return clean.length > _maxNameLength
      ? clean.substring(0, _maxNameLength)
      : clean;
}

// Vai num cabeçalho HTTP: nada de espaços ou quebras de linha.
String _checkedToken(String token) {
  if (!RegExp(r'^[0-9a-fA-F]{32,128}$').hasMatch(token)) {
    throw const ArgyInvalidInputError(
      'O código de pareamento está incompleto.',
    );
  }
  return token;
}

List<Uri> _lanUrls(List<Object?> raw) {
  final urls = [
    for (final value in raw.take(_maxAddresses))
      if (value is String) ?_lanUrl(value),
  ];
  if (urls.isEmpty) {
    throw const ArgyInvalidInputError(
      'O código não traz um endereço da rede local.',
    );
  }
  return urls;
}

Uri? _lanUrl(String value) {
  final url = Uri.tryParse(value);
  final isPlain =
      url != null &&
      url.scheme == 'http' &&
      url.userInfo.isEmpty &&
      url.path.isEmpty &&
      !url.hasQuery &&
      !url.hasFragment &&
      url.hasPort &&
      url.port > 0 &&
      url.port <= 65535;
  return isPlain && _isPrivateIpv4(url.host) ? url : null;
}

bool _isPrivateIpv4(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  final bytes = [for (final part in parts) ?_octet(part)];
  if (bytes.length != 4) return false;
  final [first, second, ...] = bytes;
  return first == 10 ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 192 && second == 168);
}

// Só a forma canônica: o resolvedor do sistema lê "010" como octal, e
// 010.0.0.1 vira o endereço público 8.0.0.1.
int? _octet(String part) {
  final value = int.tryParse(part);
  return value != null && value >= 0 && value <= 255 && '$value' == part
      ? value
      : null;
}
