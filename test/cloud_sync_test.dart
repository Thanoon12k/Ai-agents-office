import 'package:ai_agent_office/cloud_sync.dart';
import 'package:ai_agent_office/office_store.dart';
import 'package:ai_agent_office/task_engine.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryCloud {
  MemoryCloud(this.clock);
  final DateTime Function() clock;
  final accounts = <String, Map<String, CloudTask>>{};
  int sequence = 0;
  String nextVersion() =>
      clock().add(Duration(microseconds: ++sequence)).toIso8601String();
}

class AccountTransport implements CloudTaskTransport {
  AccountTransport(MemoryCloud cloud, String account)
    : cloud = cloud,
      rows = cloud.accounts.putIfAbsent(account, () => {});
  final MemoryCloud cloud;
  final Map<String, CloudTask> rows;
  bool disconnected = false;

  void connected() {
    if (disconnected) throw StateError('offline');
  }

  @override
  Future<List<CloudTask>> listActive() async {
    connected();
    return rows.values.where((item) => item.job != null).toList();
  }

  @override
  Future<CloudTask?> read(String id) async {
    connected();
    return rows[id];
  }

  @override
  Future<void> insert(OfficeJob job) async {
    connected();
    if (rows.containsKey(job.id)) throw StateError('duplicate');
    rows[job.id] = CloudTask(
      id: job.id,
      version: cloud.nextVersion(),
      job: job,
    );
  }

  @override
  Future<bool> compareAndSet(CloudTask current, OfficeJob? job) async {
    connected();
    final latest = rows[current.id];
    if (latest == null ||
        latest.job == null ||
        latest.version != current.version) {
      return false;
    }
    rows[current.id] = CloudTask(
      id: current.id,
      version: cloud.nextVersion(),
      job: job,
    );
    return true;
  }
}

void main() {
  late DateTime now;
  late MemoryCloud cloud;
  late AccountTransport owner;
  late CloudSync android, browser, stranger;

  setUp(() {
    now = DateTime.utc(2026, 12, 8);
    cloud = MemoryCloud(() => now);
    owner = AccountTransport(cloud, 'owner');
    android = CloudSync(
      transport: owner,
      clock: () => now,
      processorId: 'android',
      startAutomatically: false,
    );
    browser = CloudSync(
      transport: AccountTransport(cloud, 'owner'),
      clock: () => now,
      processorId: 'web',
      startAutomatically: false,
    );
    stranger = CloudSync(
      transport: AccountTransport(cloud, 'other-user'),
      clock: () => now,
      processorId: 'stranger',
      startAutomatically: false,
    );
  });

  tearDown(() {
    android.dispose();
    browser.dispose();
    stranger.dispose();
  });

  test(
    'same account sees updates, only creator runs, no local import',
    () async {
      final demo = OfficeStore(clock: () => now, autoRun: false);
      addTearDown(demo.dispose);
      demo.add('local only', 'offline draft', Skill.summary);
      await android.refresh();
      expect(android.store.jobs, isEmpty);
      expect(demo.jobs, hasLength(1));

      final id = android.store.add('مشروع', 'أ. ب.', Skill.summary)!;
      await android.refresh();
      await browser.refresh();
      expect(browser.store.jobs.single.id, id);
      expect(browser.store.jobs.single.status, JobStatus.running);
      expect(browser.store.ownsProcessing(browser.store.jobs.single), isFalse);

      now = now.add(OfficeStore.workPeriod);
      browser.store.tick();
      await browser.refresh();
      expect(browser.store.jobs.single.status, JobStatus.running);

      android.store.tick();
      await android.refresh();
      await browser.refresh();
      expect(browser.store.jobs.single.status, JobStatus.done);
      expect(browser.store.jobs.single.result, isNotEmpty);

      await stranger.refresh();
      expect(stranger.store.jobs, isEmpty);
    },
  );

  test(
    'delete from observer does not resurrect after old device finishes',
    () async {
      final id = android.store.add('example', 'one two', Skill.analysis)!;
      await android.refresh();
      await browser.refresh();
      browser.store.remove(id);
      await browser.refresh();
      expect(cloud.accounts['owner']?[id]?.job, isNull);

      now = now.add(OfficeStore.workPeriod);
      android.store.tick();
      await android.refresh();
      expect(android.store.jobs, isEmpty);
      expect(await owner.read(id), isNotNull);
      expect((await owner.read(id))?.job, isNull);
    },
  );

  test('concurrent additions from each device both survive', () async {
    android.store.add('android', 'one', Skill.checklist);
    browser.store.add('web', 'two', Skill.checklist);
    await Future.wait([android.refresh(), browser.refresh()]);
    await android.refresh();
    expect(android.store.jobs.map((j) => j.title).toSet(), {'android', 'web'});
  });

  test('failed writes stay local to signed-in session and retry', () async {
    await android.refresh();
    owner.disconnected = true;
    android.store.add('Retry', 'one', Skill.checklist);
    await android.refresh();
    expect(android.failed, isTrue);
    expect(android.hasPending, isTrue);
    expect(android.store.jobs.single.title, 'Retry');
    expect(cloud.accounts['owner'], isEmpty);
    await stranger.refresh();
    expect(stranger.store.jobs, isEmpty);

    owner.disconnected = false;
    await android.refresh();
    expect(android.failed, isFalse);
    expect(android.hasPending, isFalse);
    expect(cloud.accounts['owner'], hasLength(1));
  });

  test(
    'stopped task only transfers with explicit claim after timeout',
    () async {
      final id = android.store.add('resume me', 'one two', Skill.analysis)!;
      await android.refresh();
      await browser.refresh();
      expect(await browser.resume(id), isFalse);
      now = now.add(const Duration(minutes: 2));
      expect(await browser.resume(id), isTrue);
      await browser.refresh();
      expect(browser.store.ownsProcessing(browser.store.jobs.single), isTrue);

      android.store.tick();
      await android.refresh();
      expect(android.store.ownsProcessing(android.store.jobs.single), isFalse);
      expect(cloud.accounts['owner']?[id]?.job?.status, JobStatus.running);
      now = now.add(OfficeStore.workPeriod);
      browser.store.tick();
      await browser.refresh();
      expect(cloud.accounts['owner']?[id]?.job?.status, JobStatus.done);
    },
  );
}
