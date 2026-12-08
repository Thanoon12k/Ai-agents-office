import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'office_store.dart';

/// Each transport instance is bound to exactly one authenticated account.
abstract interface class CloudTaskTransport {
  Future<List<CloudTask>> listActive();
  Future<CloudTask?> read(String id);
  Future<void> insert(OfficeJob job);
  Future<bool> compareAndSet(CloudTask current, OfficeJob? job);
}

@immutable
class CloudTask {
  const CloudTask({required this.id, required this.version, required this.job});

  final String id;
  // Preserve the exact server timestamp for compare-and-set filtering.
  final String version;
  final OfficeJob? job; // null is a tombstone, not missing.
}

class _Mutation {
  const _Mutation(this.job);
  final OfficeJob? job;
}

class CloudSync extends ChangeNotifier {
  CloudSync({
    required this.transport,
    this.pollPeriod = const Duration(seconds: 5),
    DateTime Function()? clock,
    String? processorId,
    bool startAutomatically = true,
  }) : clock = clock ?? DateTime.now,
       processorId = processorId ?? _randomProcessor() {
    store = OfficeStore(
      processorId: this.processorId,
      clock: this.clock,
      onJobChanged: _record,
      autoRun: startAutomatically,
    );
    if (startAutomatically) {
      _timer = Timer.periodic(pollPeriod, (_) => unawaited(refresh()));
      unawaited(refresh());
    }
  }

  final CloudTaskTransport transport;
  final Duration pollPeriod;
  final DateTime Function() clock;
  final String processorId;
  late final OfficeStore store;
  final Map<String, _Mutation> _pending = {};
  Timer? _timer;
  bool _disposed = false;
  bool _busy = false;
  bool ready = false;
  bool failed = false;
  bool get busy => _busy;
  bool get hasPending => _pending.isNotEmpty;

  static const resumeDelay = Duration(minutes: 1);
  static String _randomProcessor() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  void _record(String id, OfficeJob? job) {
    if (_disposed) return;
    _pending[id] = _Mutation(job);
    notifyListeners();
    unawaited(Future<void>.microtask(refresh));
  }

  Future<void> refresh() async {
    if (_busy || _disposed) return;
    _busy = true;
    notifyListeners();
    try {
      // Send only task-level changes; do not treat absence in a list as a delete.
      for (final entry in _pending.entries.toList()) {
        if (_disposed) return;
        if (_pending[entry.key] != entry.value) continue;
        await _write(entry.key, entry.value.job);
        if (_pending[entry.key] == entry.value) _pending.remove(entry.key);
      }
      if (!_disposed) await _pull();
      failed = false;
    } on Object {
      failed = true;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _pull() async {
    final cloud = await transport.listActive();
    if (_disposed) return;
    final visible = {
      for (final item in cloud)
        if (item.job != null) item.id: item.job!,
    };
    // Local edits added while the connection was in flight stay visible.
    for (final entry in _pending.entries) {
      final job = entry.value.job;
      if (job == null) {
        visible.remove(entry.key);
      } else {
        visible[entry.key] = job;
      }
    }
    store.replaceCloudJobs(visible.values);
    ready = true;
  }

  Future<void> _write(String id, OfficeJob? requested) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_disposed) return;
      final current = await transport.read(id);
      if (_disposed) return;
      if (current == null) {
        if (requested != null) await transport.insert(requested);
        return;
      }
      if (current.job == null) return; // Never resurrect a deletion.
      // Only its processing session may publish a result. Deletion is valid
      // from any signed-in client of the same account.
      if (requested != null && current.job?.processorId != processorId) return;
      if (await transport.compareAndSet(current, requested)) return;
    }
    throw StateError('Task changed while synchronizing. Refresh to retry.');
  }

  /// User-driven recovery for a task whose original run stopped. The same
  /// server version is claimed atomically before this client processes it.
  Future<bool> resume(String id) async {
    if (_busy || _disposed || !ready) return false;
    _busy = true;
    notifyListeners();
    try {
      final current = await transport.read(id);
      final job = current?.job;
      final modified = current == null
          ? null
          : DateTime.tryParse(current.version);
      if (_disposed ||
          current == null ||
          job == null ||
          job.status == JobStatus.done ||
          _pending.containsKey(id) ||
          modified == null ||
          clock().difference(modified) < resumeDelay) {
        return false;
      }
      final claimed = OfficeJob(
        id: job.id,
        title: job.title,
        input: job.input,
        skill: job.skill,
        status: JobStatus.queued,
        created: job.created,
        processorId: processorId,
      );
      if (!await transport.compareAndSet(current, claimed)) return false;
      if (!_disposed) await _pull();
      failed = false;
      return !_disposed;
    } on Object {
      failed = true;
      return false;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _pending.clear();
    store.dispose();
    super.dispose();
  }
}
