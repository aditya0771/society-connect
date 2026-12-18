import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:society_connect/core/theme/app_theme.dart';
import 'package:society_connect/features/auth/presentation/login_screen.dart';

void main() {
  testWidgets('LoginScreen renders Email/Gmail and Mobile OTP tabs cleanly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const LoginScreen(),
        ),
      ),
    );

    expect(find.text('SocietyConnect'), findsOneWidget);
    expect(find.text('Email / Gmail'), findsOneWidget);
    expect(find.text('Mobile OTP'), findsOneWidget);
    expect(find.text('Continue with Google / Gmail'), findsOneWidget);

    await tester.ensureVisible(find.text('Mobile OTP'));
    await tester.tap(find.text('Mobile OTP'));
    await tester.pumpAndSettle();
    expect(find.text('Indian Mobile Number'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });
}
