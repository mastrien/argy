final RegExp _safeSyncId = RegExp(r'^[A-Za-z0-9_:-][A-Za-z0-9_.:-]{0,99}$');

/// Um `id` vindo da rede vira nome de arquivo e de pasta: sem barra e sem
/// começar por ponto. Os do Argy (`media-…`, `pl-…`, `playlist-…`) cabem.
bool isSafeSyncId(String id) => _safeSyncId.hasMatch(id);
