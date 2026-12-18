import 'package:argy/domain/downloads/download_activity_notice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retorna null quando não há downloads nem envios ativos', () {
    expect(
      describeBackgroundTransferActivity(downloadsCount: 0, uploadsCount: 0),
      isNull,
    );
    expect(
      describeBackgroundTransferActivity(downloadsCount: -2, uploadsCount: -1),
      isNull,
    );
  });

  test('descreve apenas downloads, apenas envios e ambos combinados', () {
    expect(
      describeBackgroundTransferActivity(downloadsCount: 1, uploadsCount: 0),
      const BackgroundTransferNotice(
        title: downloadActivityNoticeTitle,
        text: '1 download em andamento',
      ),
    );
    expect(
      describeBackgroundTransferActivity(downloadsCount: 3, uploadsCount: 0),
      const BackgroundTransferNotice(
        title: downloadActivityNoticeTitle,
        text: '3 downloads em andamento',
      ),
    );
    expect(
      describeBackgroundTransferActivity(downloadsCount: 0, uploadsCount: 1),
      const BackgroundTransferNotice(
        title: uploadActivityNoticeTitle,
        text: '1 faixa sendo enviada ao computador',
      ),
    );
    expect(
      describeBackgroundTransferActivity(downloadsCount: 0, uploadsCount: 2),
      const BackgroundTransferNotice(
        title: uploadActivityNoticeTitle,
        text: '2 faixas sendo enviadas ao computador',
      ),
    );
    expect(
      describeBackgroundTransferActivity(downloadsCount: 1, uploadsCount: 2),
      const BackgroundTransferNotice(
        title: transferActivityNoticeTitle,
        text: '3 transferências em andamento',
      ),
    );
  });
}
