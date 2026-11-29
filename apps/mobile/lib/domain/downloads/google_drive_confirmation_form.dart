final RegExp _formPattern = RegExp(
  r'<form\b([^>]*)>(.*?)</form>',
  caseSensitive: false,
  dotAll: true,
);
final RegExp _inputPattern = RegExp(r'<input\b[^>]*>', caseSensitive: false);

String? _readHtmlAttribute(String tag, String attribute) {
  final match = RegExp(
    '$attribute\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\')',
    caseSensitive: false,
  ).firstMatch(tag);
  final value = match?.group(1) ?? match?.group(2);
  return value?.replaceAll('&amp;', '&');
}

/// O Drive responde com um formulário HTML (id `download-form`) em vez do
/// arquivo quando ele passa de ~100 MB e o antivírus não consegue varrê-lo; os
/// campos `confirm`/`uuid` ocultos precisam voltar na URL de ação.
Uri? extractGoogleDriveConfirmationUrl(String html, Uri requestUrl) {
  final form = _formPattern.firstMatch(html);
  if (form == null) return null;
  final action = _readHtmlAttribute(form.group(1)!, 'action');
  if (action == null) return null;
  final target = requestUrl.resolve(action);
  final parameters = <String, String>{...target.queryParameters};
  for (final input in _inputPattern.allMatches(form.group(2)!)) {
    final name = _readHtmlAttribute(input.group(0)!, 'name');
    final value = _readHtmlAttribute(input.group(0)!, 'value');
    if (name != null && value != null) parameters[name] = value;
  }
  return target.replace(queryParameters: parameters);
}
