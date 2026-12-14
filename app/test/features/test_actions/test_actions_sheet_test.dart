import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/test_actions/presentation/test_actions_sheet.dart';
import 'package:opotest/models/local_user.dart';
import 'package:opotest/state/app_state.dart';
import 'package:provider/provider.dart';

import '../../helpers/database_helper.dart';

void main() {
  late AppDatabase db;
  late AppState appState;
  final user = LocalUser(id: 'user-1', name: 'Usuario', createdAt: DateTime(2026));

  setUp(() async {
    db = await setUpTestDatabase();
    await db.upsertUser(user);
    await db.upsertOfficialTest(sampleTestJson(id: '1001', name: 'Test de la Constitución'));
    appState = AppState(db)..activeUser = user;
  });

  tearDown(tearDownTestDatabase);

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [Provider<AppDatabase>.value(value: db), ChangeNotifierProvider<AppState>.value(value: appState)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () => showTestActionsSheet(context, testId: '1001', displayIndex: 3),
                    child: const Text('abrir'),
                  ),
            ),
          ),
        ),
      ),
    );
  }

  /// Las consultas a SQLite (FFI) necesitan tiempo real fuera del reloj falso.
  Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra nombre y opciones del test', (tester) async {
    await pumpHost(tester);
    await tapAndWait(tester, find.text('abrir'));

    expect(find.text('Test de la Constitución'), findsOneWidget);
    expect(find.text('Test 03 · 4 preguntas'), findsOneWidget);
    expect(find.text('Añadir a favoritos'), findsOneWidget);
    expect(find.text('Ver detalles'), findsOneWidget);
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Eliminar'), findsOneWidget);
  });

  testWidgets('añadir a favoritos guarda y avisa a las pantallas', (tester) async {
    await pumpHost(tester);
    final generation = appState.progressGeneration;
    await tapAndWait(tester, find.text('abrir'));
    await tapAndWait(tester, find.text('Añadir a favoritos'));

    final favorites = await tester.runAsync(() => db.favoriteTestIds(user.id));
    expect(favorites, {'1001'});
    expect(appState.progressGeneration, greaterThan(generation));
    expect(find.text('Añadido a favoritos'), findsOneWidget);
  });

  testWidgets('cancelar la eliminación no oculta el test', (tester) async {
    await pumpHost(tester);
    await tapAndWait(tester, find.text('abrir'));
    await tapAndWait(tester, find.text('Eliminar'));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tapAndWait(tester, find.text('Cancelar'));

    expect(await tester.runAsync(db.hiddenTestIds), isEmpty);
  });

  testWidgets('confirmar la eliminación oculta el test y Deshacer lo restaura', (tester) async {
    await pumpHost(tester);
    await tapAndWait(tester, find.text('abrir'));
    await tapAndWait(tester, find.text('Eliminar'));
    await tapAndWait(tester, find.widgetWithText(TextButton, 'Eliminar'));

    expect(await tester.runAsync(db.hiddenTestIds), {'1001'});
    expect(find.text('Test eliminado de la lista'), findsOneWidget);

    await tapAndWait(tester, find.text('Deshacer'));
    expect(await tester.runAsync(db.hiddenTestIds), isEmpty);
  });
}
