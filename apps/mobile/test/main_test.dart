import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:argy/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('entrypoint sobe o app com a versão declarada', (tester) async {
    app.main();
    await tester.pump();

    expect(find.text('Versão $argyMobileAppVersion'), findsOneWidget);
  });
}
