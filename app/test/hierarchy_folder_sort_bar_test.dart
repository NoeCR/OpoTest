import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/models/hierarchy_folder_sort_mode.dart';
import 'package:opotest/widgets/hierarchy_folder_sort_bar.dart';

void main() {
  testWidgets('el candado solo aparece en orden personalizado', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HierarchyFolderSortBar(
            selected: HierarchyFolderSortMode.temario,
            onSelected: (_) {},
            onToggleCustomLock: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.lock_rounded), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HierarchyFolderSortBar(
            selected: HierarchyFolderSortMode.custom,
            customOrderLocked: true,
            onSelected: (_) {},
            onToggleCustomLock: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HierarchyFolderSortBar(
            selected: HierarchyFolderSortMode.custom,
            customOrderLocked: false,
            onSelected: (_) {},
            onToggleCustomLock: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
  });
}