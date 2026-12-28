import 'package:ai_agent_office/main.dart';
import 'package:ai_agent_office/office_store.dart';
import 'package:ai_agent_office/task_engine.dart';
// Existing Flutter SDK Material API, as used by this app.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Play local mode permits deleting tasks without account',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? persisted;
      final store = OfficeStore(autoRun: false, save: (value) async {persisted = value;});
      addTearDown(store.dispose);
      store.add('demo', 'synthetic only', Skill.checklist);
      await tester.pumpWidget(OfficeApp(store: store));
      await tester.pump();
      expect(find.text('دخول أو إنشاء حساب'), findsNothing);
      await tester.tap(find.text('حذف المهام المحلية'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('حذف'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(store.jobs, isEmpty);
      expect(persisted, '[]');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  // This specific widget is only present in the standalone Play build.
  skip: !(const bool.fromEnvironment('PLAY_LOCAL_ONLY')));
}
