import 'package:client/database/database.dart';
import 'package:client/main.dart';
import 'package:client/providers/auth_provider.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthNotifier extends AuthNotifier {
  final AuthState initial;
  FakeAuthNotifier(this.initial);

  @override
  AuthState build() => initial;

  @override
  Future<void> logout() async {
    state = AuthState();
  }
}

void main() {
  testWidgets('Home screen renders blank with drawer containing Home, Calendar, and Logout',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify home screen is rendered
    expect(find.text('Home'), findsOneWidget);

    // Open drawer
    final ScaffoldState state = tester.firstState(find.byType(Scaffold));
    state.openDrawer();
    await tester.pumpAndSettle();

    // Drawer should have Home, Calendar, Projects, and Logout
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);

    await db.close();
  });
}
