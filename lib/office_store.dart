import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'task_engine.dart';

enum JobStatus { queued, running, done }

@immutable
class OfficeJob {
  const OfficeJob({
    required this.id,
    required this.title,
    required this.input,
    required this.skill,
    required this.status,
    required this.created,
    this.started,
    this.result,
  });

  final String id;
  final String title;
  final String input;
  final Skill skill;
  final JobStatus status;
  final DateTime created;
  final DateTime? started;
  final String? result;

  OfficeJob begin(DateTime now) => OfficeJob(
    id: id,
    title: title,
    input: input,
    skill: skill,
    status: JobStatus.running,
    created: created,
    started: now,
  );

  OfficeJob finish() => OfficeJob(
    id: id,
    title: title,
    input: input,
    skill: skill,
    status: JobStatus.done,
    created: created,
    started: started,
    result: performTask(skill, input),
  );

  double progress(DateTime now) {
    if (status != JobStatus.running || started == null) {
      return status == JobStatus.done ? 1 : 0;
    }
    return (now.difference(started!).inMilliseconds /
            OfficeStore.workPeriod.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'input': input,
    'skill': skill.name,
    'status': status.name,
    'created': created.toIso8601String(),
    'started': started?.toIso8601String(),
    'result': result,
  };

  static OfficeJob fromJson(Map<String, Object?> map) => OfficeJob(
    id: map['id']! as String,
    title: map['title']! as String,
    input: map['input']! as String,
    skill: Skill.values.byName(map['skill']! as String),
    status: JobStatus.values.byName(map['status']! as String),
    created: DateTime.parse(map['created']! as String),
    started: map['started'] == null
        ? null
        : DateTime.parse(map['started']! as String),
    result: map['result'] as String?,
  );
}

typedef SaveJobs = Future<void> Function(String value);

class OfficeStore extends ChangeNotifier {
  OfficeStore({
    List<OfficeJob> initial = const [],
    DateTime Function()? clock,
    this.save,
    bool autoRun = true,
  }) : _jobs = [...initial],
       clock = clock ?? DateTime.now {
    tick();
    if (autoRun) {
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => tick());
    }
  }

  static const workPeriod = Duration(milliseconds: 3600);
  static const maxJobs = 60;
  final DateTime Function() clock;
  final SaveJobs? save;
  final List<OfficeJob> _jobs;
  final math.Random _random = math.Random();
  Future<void> _saveTail = Future.value();
  Timer? _timer;
  bool _disposed = false;
  bool saveFailed = false;
  List<OfficeJob> get jobs => List.unmodifiable(_jobs.reversed);

  static List<OfficeJob> decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final data = jsonDecode(raw) as List<Object?>;
      return [
        for (final entry in data.take(maxJobs))
          OfficeJob.fromJson((entry! as Map).cast<String, Object?>()),
      ];
    } on Object {
      return [];
    }
  }

  OfficeJob? current(Skill skill) {
    for (final job in _jobs) {
      if (job.skill == skill && job.status == JobStatus.running) return job;
    }
    return null;
  }

  String? add(String title, String text, Skill skill) {
    final input = text.trim();
    if (input.isEmpty ||
        input.length > taskInputLimit ||
        _jobs.length >= maxJobs) {
      return null;
    }
    final now = clock();
    final id = '${now.microsecondsSinceEpoch}-${_random.nextInt(1 << 20)}';
    final label = title.trim();
    _jobs.add(
      OfficeJob(
        id: id,
        title: label.isEmpty ? 'مهمة بدون عنوان' : label,
        input: input,
        skill: skill,
        status: JobStatus.queued,
        created: now,
      ),
    );
    tick(changed: true);
    return id;
  }

  void remove(String id) {
    _jobs.removeWhere((job) => job.id == id);
    tick(changed: true);
  }

  void tick({bool changed = false}) {
    final now = clock();
    for (var index = 0; index < _jobs.length; index++) {
      final job = _jobs[index];
      if (job.status == JobStatus.running &&
          (job.started == null || job.progress(now) >= 1)) {
        _jobs[index] = job.finish();
        changed = true;
      }
    }
    for (final skill in Skill.values) {
      if (current(skill) != null) continue;
      final index = _jobs.indexWhere(
        (job) => job.status == JobStatus.queued && job.skill == skill,
      );
      if (index == -1) continue;
      _jobs[index] = _jobs[index].begin(now);
      changed = true;
    }
    if (changed) _persist();
    if (changed || _jobs.any((job) => job.status == JobStatus.running)) {
      notifyListeners();
    }
  }

  void _persist() {
    final writer = save;
    if (writer == null) return;
    final snapshot = jsonEncode(_jobs.map((job) => job.toJson()).toList());
    _saveTail = _saveTail.then((_) async {
      try {
        await writer(snapshot);
        if (saveFailed) {
          saveFailed = false;
          if (!_disposed) notifyListeners();
        }
      } on Object {
        if (!saveFailed) {
          saveFailed = true;
          if (!_disposed) notifyListeners();
        }
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
