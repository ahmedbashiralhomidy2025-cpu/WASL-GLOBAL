import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wasl_global/auth_screen.dart';

void main() {
  testWidgets('WASL authentication screen renders', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AuthScreen(onLocaleChanged: (_) {})));
    expect(find.text('WASL GLOBAL'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
  });

  testWidgets('registration mode requests a display name', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AuthScreen(onLocaleChanged: (_) {})));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('Display name'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
    expect(find.text('Already have an account? Sign in'), findsOneWidget);
  });

  testWidgets('invalid credentials are rejected before a network request', (tester) async {
    await tester.pumpWidget(MaterialApp(home: AuthScreen(onLocaleChanged: (_) {})));
    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('أدخل بريداً صحيحاً وكلمة مرور من 8 أحرف على الأقل.'), findsOneWidget);
  });
}
