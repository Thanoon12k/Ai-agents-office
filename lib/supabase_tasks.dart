import 'package:supabase_flutter/supabase_flutter.dart';

import 'cloud_sync.dart';
import 'office_store.dart';

class SupabaseTasks implements CloudTaskTransport {
  SupabaseTasks(this.client, this.userId);
  final SupabaseClient client;
  final String userId;
  static const _table = 'agent_office_tasks';
  static const _columns = 'id,payload,updated_at,deleted_at';
  static const _timeout = Duration(seconds: 12);

  SupabaseQueryBuilder get _rows {
    if (client.auth.currentUser?.id != userId) {
      throw StateError('Account changed before cloud operation.');
    }
    return client.from(_table);
  }

  @override
  Future<List<CloudTask>> listActive() async {
    final rows = await _rows
        .select(_columns)
        .eq('user_id', userId)
        .isFilter('deleted_at', null)
        .order('updated_at', ascending: false)
        .order('id', ascending: false)
        .limit(OfficeStore.maxJobs)
        .timeout(_timeout);
    return rows.map(_parse).toList();
  }

  @override
  Future<CloudTask?> read(String id) async {
    final row = await _rows
        .select(_columns)
        .eq('user_id', userId)
        .eq('id', id)
        .maybeSingle()
        .timeout(_timeout);
    return row == null ? null : _parse(row);
  }

  @override
  Future<void> insert(OfficeJob job) async {
    await _rows
        .insert({'user_id': userId, 'id': job.id, 'payload': job.toJson()})
        .timeout(_timeout);
  }

  @override
  Future<bool> compareAndSet(CloudTask current, OfficeJob? job) async {
    final row = await _rows
        .update(
          job == null
              ? {
                  'payload': <String, Object?>{},
                  'deleted_at': DateTime.now().toUtc().toIso8601String(),
                }
              : {'payload': job.toJson()},
        )
        .eq('user_id', userId)
        .eq('id', current.id)
        .eq('updated_at', current.version)
        .isFilter('deleted_at', null)
        .select('id')
        .maybeSingle()
        .timeout(_timeout);
    return row != null;
  }

  static CloudTask _parse(Map<String, dynamic> row) {
    final id = row['id'] as String;
    OfficeJob? job;
    if (row['deleted_at'] == null) {
      job = OfficeJob.fromJson((row['payload'] as Map).cast<String, Object?>());
      if (job.id != id) throw const FormatException('Task ID mismatch.');
    }
    return CloudTask(id: id, version: row['updated_at'] as String, job: job);
  }
}
