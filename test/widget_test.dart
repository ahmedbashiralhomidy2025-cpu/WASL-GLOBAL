import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wasl_global/auth_screen.dart';

void main() {
  testWidgets('WASL authentication screen renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AuthScreen()));
    expect(find.text('WASL GLOBAL'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });
}
