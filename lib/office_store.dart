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
    this.processorId,
    this.started,
    this.result,
  });

  final String id;
  final String title;
  final String input;
  final Skill skill;
  final JobStatus status;
  final DateTime created;
  final String? processorId;
  final DateTime? started;
  final String? result;

  OfficeJob begin(DateTime now) => OfficeJob(
    id: id,
    title: title,
    input: input,
    skill: skill,
    status: JobStatus.running,
    created: created,
    processorId: processorId,
    started: now,
  );

  OfficeJob finish() => OfficeJob(
    id: id,
    title: title,
    input: input,
    skill: skill,
    status: JobStatus.done,
    created: created,
    processorId: processorId,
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
    'created': created.toUtc().toIso8601String(),
    'started': started?.toUtc().toIso8601String(),
    if (processorId != null) '_processor_id': processorId,
    'result': result,
  };

  static OfficeJob fromJson(Map<String, Object?> map) => OfficeJob(
    id: map['id']! as String,
    title: map['title']! as String,
    input: map['input']! as String,
    skill: Skill.values.byName(map['skill']! as String),
    status: JobStatus.values.byName(map['status']! as String),
    created: DateTime.parse(map['created']! as String),
    processorId: map['_processor_id'] as String?,
    started: map['started'] == null
        ? null
        : DateTime.parse(map['started']! as String),
    result: map['result'] as String?,
  );
}

typedef JobChange = void Function(String id, OfficeJob? job);

typedef SaveJobs = Future<void> Function(String value);

class OfficeStore extends ChangeNotifier {
  OfficeStore({
    List<OfficeJob> initial = const [],
    DateTime Function()? clock,
    this.save,
    this.processorId,
    this.onJobChanged,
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
  final String? processorId;
  final JobChange? onJobChanged;
  final List<OfficeJob> _jobs;
  final math.Random _random = math.Random.secure();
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
    final entropy = List.generate(
      8,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final id = '${now.microsecondsSinceEpoch}-$entropy';
    final label = title.trim();
    _jobs.add(
      OfficeJob(
        id: id,
        title: label.isEmpty ? 'مهمة بدون عنوان' : label,
        input: input,
        skill: skill,
        status: JobStatus.queued,
        created: now,
        processorId: processorId,
      ),
    );
    onJobChanged?.call(id, _jobs.last);
    tick(changed: true);
    return id;
  }

  void remove(String id) {
    final length = _jobs.length;
    _jobs.removeWhere((job) => job.id == id);
    if (length == _jobs.length) return;
    onJobChanged?.call(id, null);
    tick(changed: true);
  }

  /// Clear the independent on-device store, including a retry of a failed
  /// persistence attempt. Do not use this to clear account-scoped cloud rows.
  Future<void> clearLocal() async {
    if (_disposed || processorId != null) throw StateError('Not a local store');
    _jobs.clear();
    _persist();
    notifyListeners();
    await _saveTail;
  }

  /// A cloud snapshot is not a user edit and is never written back wholesale.
  void replaceCloudJobs(Iterable<OfficeJob> jobs) {
    if (processorId == null || _disposed) return;
    _jobs
      ..clear()
      ..addAll(jobs);
    _jobs.sort((a, b) {
      final order = a.created.compareTo(b.created);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    tick(changed: true);
  }

  bool ownsProcessing(OfficeJob job) =>
      processorId == null || job.processorId == processorId;

  void tick({bool changed = false}) {
    final now = clock();
    for (var index = 0; index < _jobs.length; index++) {
      final job = _jobs[index];
      if (ownsProcessing(job) &&
          job.status == JobStatus.running &&
          (job.started == null || job.progress(now) >= 1)) {
        _jobs[index] = job.finish();
        onJobChanged?.call(job.id, _jobs[index]);
        changed = true;
      }
    }
    for (final skill in Skill.values) {
      if (_jobs.any(
        (job) =>
            ownsProcessing(job) &&
            job.skill == skill &&
            job.status == JobStatus.running,
      )) {
        continue;
      }
      final index = _jobs.indexWhere(
        (job) =>
            ownsProcessing(job) &&
            job.status == JobStatus.queued &&
            job.skill == skill,
      );
      if (index == -1) continue;
      _jobs[index] = _jobs[index].begin(now);
      onJobChanged?.call(_jobs[index].id, _jobs[index]);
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
