import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/widgets/daily_goal_picker.dart';

void main() {
  testWidgets('muestra presets y aplica personalizado', (tester) async {
    var goal = 40;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyGoalPicker(
            dailyGoal: goal,
            onDailyGoalChanged: (v) => goal = v,
          ),
        ),
      ),
    );

    expect(find.text('40'), findsOneWidget);
    expect(find.text('Personalizado'), findsOneWidget);

    await tester.tap(find.text('Personalizado'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '120');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(goal, 120);
  });

  testWidgets('con valor personalizado guardado marca Personalizado', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DailyGoalPicker(
            dailyGoal: 150,
            onDailyGoalChanged: (_) {},
          ),
        ),
      ),
    );

    final customChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Personalizado'),
    );
    expect(customChip.selected, isTrue);
    expect(find.text('150'), findsOneWidget);
  });
}