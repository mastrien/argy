import 'package:argy/domain/downloads/google_drive_confirmation_form.dart';
import 'package:flutter_test/flutter_test.dart';

const String _virusWarningPage = '''
<html><body><p>Google Drive can't scan this file for viruses.</p>
<form id="download-form" action="https://drive.usercontent.google.com/download" method="get">
<input type="hidden" name="id" value="FILE123">
<input type="hidden" name="export" value="download">
<input type="hidden" name="confirm" value="t">
<input type="hidden" name="uuid" value="u-1&amp;2">
<input type="submit" value="Download anyway">
</form></body></html>''';

void main() {
  final requestUrl = Uri.parse('https://drive.google.com/uc?id=FILE123');

  test('monta a URL de confirmação com confirm e uuid', () {
    final url = extractGoogleDriveConfirmationUrl(
      _virusWarningPage,
      requestUrl,
    );

    expect(url!.host, 'drive.usercontent.google.com');
    expect(url.path, '/download');
    expect(url.queryParameters, {
      'id': 'FILE123',
      'export': 'download',
      'confirm': 't',
      'uuid': 'u-1&2',
    });
  });

  test('resolve action relativa contra a URL da requisição', () {
    final url = extractGoogleDriveConfirmationUrl(
      '<form action="/uc?export=download"><input name="confirm" value="x"></form>',
      requestUrl,
    );

    expect(url!.host, 'drive.google.com');
    expect(url.queryParameters, {'export': 'download', 'confirm': 'x'});
  });

  test('aceita aspas simples e ignora inputs sem valor', () {
    final url = extractGoogleDriveConfirmationUrl(
      "<FORM ACTION='https://h.example/d'><INPUT NAME='a' VALUE='1'><input name='b'></FORM>",
      requestUrl,
    );

    expect(url!.queryParameters, {'a': '1'});
  });

  test('página de login ou sem formulário não gera URL', () {
    expect(
      extractGoogleDriveConfirmationUrl('<html>Faça login</html>', requestUrl),
      isNull,
    );
    expect(
      extractGoogleDriveConfirmationUrl(
        '<form><input name="a" value="1"></form>',
        requestUrl,
      ),
      isNull,
    );
  });
}
