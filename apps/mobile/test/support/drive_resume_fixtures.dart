import 'package:argy/services/drive_http_port.dart';

import 'fake_drive_http.dart';

final Uri driveResumeUrl = Uri.parse('https://drive.google.com/uc?id=FILE1');
const String driveResumeTempPath = '/staging/j1/drive_FILE1.mp4';
final List<int> wholeDriveVideo = [...mp4Header, 1, 2, 3, 4, 5, 6, 7, 8];

Stream<List<int>> streamDroppingAfter(List<int> bytes) async* {
  yield bytes;
  throw Exception('Connection closed while receiving data');
}

/// Primeira resposta: manda `sent` bytes de `wholeDriveVideo` e cai.
DriveHttpResponse droppedDriveResponse(int sent, {int? total}) =>
    DriveHttpResponse(
      statusCode: 200,
      contentType: 'video/mp4',
      contentDisposition: 'attachment; filename="Aula.mp4"',
      contentLength: total ?? wholeDriveVideo.length,
      body: streamDroppingAfter(wholeDriveVideo.sublist(0, sent)),
    );

DriveHttpResponse driveTailResponse(
  int from, {
  int? start,
  int? total,
  List<int>? body,
}) => DriveHttpResponse(
  statusCode: 206,
  contentType: 'video/mp4',
  contentRange:
      'bytes ${start ?? from}-${(total ?? wholeDriveVideo.length) - 1}/'
      '${total ?? wholeDriveVideo.length}',
  body: Stream.value(body ?? wholeDriveVideo.sublist(from)),
);

DriveHttpResponse wholeDriveResponse() => DriveHttpResponse(
  statusCode: 200,
  contentType: 'video/mp4',
  contentLength: wholeDriveVideo.length,
  body: Stream.value(wholeDriveVideo),
);
