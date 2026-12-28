import 'package:ai_agent_office/main.dart' as app;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Native Android local Play screenshots using only sample tasks', (tester) async {
    Future<void> waitFrame([int ms=500]) async {
      await tester.pump();
      await tester.pump(Duration(milliseconds:ms));
    }
    var converted=false;
    Future<void> capture(String name) async {
      if(!converted){await binding.convertFlutterSurfaceToImage();converted=true;}
      await waitFrame();
      await binding.takeScreenshot(name);
      await waitFrame();
    }
    await app.main();
    await waitFrame(1100);
    expect(find.text('دخول أو إنشاء حساب'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('new-task')));
    await tester.tap(find.byKey(const Key('new-task')));
    await waitFrame();
    await tester.ensureVisible(find.byKey(const Key('example-task')));
    await tester.tap(find.byKey(const Key('example-task')));
    await tester.ensureVisible(find.byKey(const Key('submit-task')));
    await tester.tap(find.byKey(const Key('submit-task')));
    await waitFrame(4200);
    await capture('01-office');
    await tester.tap(find.text('المهام').last);
    await waitFrame();
    await capture('02-tasks');
    final tile = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('job-')).first;
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await waitFrame();
    expect(find.byKey(const Key('task-output')), findsOneWidget);
    await capture('03-result');
  });
}
