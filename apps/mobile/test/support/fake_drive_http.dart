import 'dart:convert';

import 'package:argy/services/drive_http_port.dart';

DriveHttpResponse driveResponse({
  int statusCode = 200,
  String contentType = '',
  String? disposition,
  List<List<int>> chunks = const [],
}) => DriveHttpResponse(
  statusCode: statusCode,
  contentType: contentType,
  contentDisposition: disposition,
  body: Stream.fromIterable(chunks),
);

DriveHttpResponse htmlResponse(String html) => driveResponse(
  contentType: 'text/html; charset=utf-8',
  chunks: [utf8.encode(html)],
);

class FakeDriveHttp implements DriveHttpPort {
  FakeDriveHttp(List<DriveHttpResponse> responses)
    : _responses = [...responses];

  final List<DriveHttpResponse> _responses;
  final List<Uri> requested = [];
  final List<int> rangeStarts = [];

  @override
  Future<DriveHttpResponse> get(Uri url, {int rangeStart = 0}) async {
    requested.add(url);
    rangeStarts.add(rangeStart);
    return _responses.removeAt(0);
  }

  bool closed = false;
  void Function()? onClose;

  @override
  Future<void> close() async {
    closed = true;
    onClose?.call();
  }
}

const List<int> mp4Header = [
  0,
  0,
  0,
  0x18,
  0x66,
  0x74,
  0x79,
  0x70,
  0x6D,
  0x70,
  0x34,
  0x32,
];

const String virusWarningHtml = '''
<html><form id="download-form" action="https://drive.usercontent.google.com/download">
<input type="hidden" name="id" value="FILE1">
<input type="hidden" name="confirm" value="t">
<input type="hidden" name="uuid" value="abc-123">
</form></html>''';
