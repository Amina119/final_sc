import 'package:final_sc/core/mock/mock_db.dart';
import 'package:final_sc/core/providers.dart';
import 'package:final_sc/features/auth/data/auth_mock_repository.dart';
import 'package:final_sc/features/auth/presentation/auth_controller.dart';
import 'package:final_sc/features/auth/presentation/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';

void main() {
  Future<void> pumpLogin(WidgetTester tester) => pumpScreen(
        tester,
        const LoginScreen(),
        overrides: [
          authRepositoryProvider
              .overrideWithValue(AuthMockRepository(MockDb(latency: Duration.zero))),
        ],
      );

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(LoginScreen)));

  testWidgets('validates empty fields', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();
    expect(find.text('Required'), findsNWidgets(2));
  });

  testWidgets('shows an error for wrong credentials', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login_email')), 'admin@school.cm');
    await tester.enterText(find.byKey(const Key('login_password')), 'wrong');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password.'), findsOneWidget);
    expect(container(tester).read(sessionProvider).isAuthenticated, isFalse);
  });

  testWidgets('logs in and remembers the email', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login_email')), 'finance@school.cm');
    await tester.enterText(find.byKey(const Key('login_password')), 'password');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();

    final c = container(tester);
    expect(c.read(sessionProvider).isAuthenticated, isTrue);
    expect(c.read(sessionProvider).user!.email, 'finance@school.cm');
    expect(c.read(preferencesStoreProvider).rememberedEmail, 'finance@school.cm');
    expect(find.byKey(const Key('login_error')), findsNothing);
  });
}
