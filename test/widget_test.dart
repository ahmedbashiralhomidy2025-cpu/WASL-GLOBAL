import 'package:flutter_test/flutter_test.dart';
import 'package:wasl_global/main.dart';

void main() {
  testWidgets('WASL app opens and shows brand title', (tester) async {
    await tester.pumpWidget(const WaslApp());
    expect(find.text('WASL'), findsWidgets);
  });
}
