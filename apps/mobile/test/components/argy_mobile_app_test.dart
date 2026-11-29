import 'package:argy/components/argy_mobile_app.dart';
import 'package:argy/domain/mobile_runtime_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('sobe exibindo nome e versão do app', (tester) async {
    await tester.pumpWidget(
      ArgyMobileApp(health: evaluateMobileRuntimeHealth('9.8.7')),
    );

    expect(find.text('Argy'), findsOneWidget);
    expect(find.text('Versão 9.8.7'), findsOneWidget);
  });
}
