import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kodoflow/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('KodoFlow studio renders', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const KodoFlowApp());
    await tester.pumpAndSettle();
    expect(find.text('KodoFlow'), findsWidgets);
    expect(find.text('Run'), findsOneWidget);
  });

  testWidgets('compact layout can create workflows and add actions', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KodoFlowApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('New Workflow'));
    await tester.pumpAndSettle();
    expect(find.text('Untitled Workflow'), findsOneWidget);

    await tester.tap(find.text('Add Action'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wait').last);
    await tester.pumpAndSettle();
    expect(find.text('wait'), findsOneWidget);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('wait'), findsNothing);

    await tester.tap(find.byTooltip('Redo'));
    await tester.pumpAndSettle();
    expect(find.text('wait'), findsOneWidget);
  });

  testWidgets('desktop action library adds a step', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const KodoFlowApp());
    await tester.pumpAndSettle();

    final action = find.text('Write Log');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Write Log'), findsNWidgets(2));
  });
}
