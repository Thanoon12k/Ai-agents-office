import 'dart:convert';

import 'package:ai_agent_office/office_store.dart';
import 'package:ai_agent_office/task_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('workers run independently; a worker handles its queue in order', () {
    var now = DateTime(2026, 12, 8);
    final snapshots = <String>[];
    final store = OfficeStore(
      clock: () => now,
      autoRun: false,
      save: (value) async {
        snapshots.add(value);
      },
    );
    addTearDown(store.dispose);
    final a = store.add('الفحص', 'جرّب التطبيق', Skill.checklist);
    final b = store.add('النشر', 'جهّز النسخة', Skill.checklist);
    final c = store.add('ملخص', 'الشغل جاهز.', Skill.summary);
    expect(store.current(Skill.checklist)?.id, a);
    expect(store.current(Skill.summary)?.id, c);
    expect(
      store.jobs.firstWhere((job) => job.id == b).status,
      JobStatus.queued,
    );

    now = now.add(OfficeStore.workPeriod);
    store.tick();
    expect(store.current(Skill.checklist)?.id, b);
    final finished = store.jobs.firstWhere((job) => job.id == a);
    expect(finished.result, '☐  جرّب التطبيق');
    expect(store.current(Skill.summary), isNull);

    final snapshot = jsonEncode(
      store.jobs.reversed.map((job) => job.toJson()).toList(),
    );
    final restored = OfficeStore(
      initial: OfficeStore.decode(snapshot),
      clock: () => now.add(OfficeStore.workPeriod),
      autoRun: false,
    );
    addTearDown(restored.dispose);
    expect(restored.jobs.every((job) => job.status == JobStatus.done), isTrue);
    restored.remove(b!);
    expect(restored.jobs.any((job) => job.id == b), isFalse);
  });
}
