import 'package:ai_agent_office/main.dart';
import 'package:ai_agent_office/office_store.dart';
// Keep Flutter SDK Material while it supports the target toolchain.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'assign from RTL office, see completion in the task list and read output',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var now = DateTime(2026, 12, 8);
      final store = OfficeStore(clock: () => now, autoRun: false);
      addTearDown(store.dispose);
      await tester.pumpWidget(OfficeApp(store: store));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('مقر الوكلاء'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.text('مقر الوكلاء'))),
        TextDirection.rtl,
      );
      await tester.tap(find.byKey(const Key('new-task')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('example-task')));
      await tester.ensureVisible(find.byKey(const Key('submit-task')));
      await tester.tap(find.byKey(const Key('submit-task')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final id = store.jobs.single.id;
      expect(store.jobs.single.status, JobStatus.running);
      now = now.add(OfficeStore.workPeriod);
      store.tick();
      await tester.pump();
      await tester.tap(find.text('المهام').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(ValueKey('job-$id')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final output = tester.widget<SelectableText>(
        find.byKey(const Key('task-output')),
      );
      expect(
        output.data,
        '☐  جهّز نسخة العرض\n☐  تأكد من رابط المتجر\n☐  دزّ النسخة للفريق',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
