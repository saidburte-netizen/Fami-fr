import '../local/app_database.dart';
import '../models/common.dart';
import 'remote_gateway.dart';

/// Outcome of one synchronisation run.
class SyncResult {
  const SyncResult({
    required this.ok,
    this.pushed = 0,
    this.pulled = 0,
    this.deleted = 0,
    this.conflicts = 0,
    this.skipped = 0,
    this.error,
    this.startedAt,
  });

  final bool ok;
  final int pushed;
  final int pulled;
  final int deleted;
  final int conflicts;

  /// Queue entries left untouched because they belong to another workspace (e.g. guest rows).
  final int skipped;
  final String? error;
  final String? startedAt;

  String get summary {
    if (!ok) return 'Sync failed: ${error ?? 'unknown error'}';
    return 'Synced: $pushed pushed, $pulled pulled, $deleted deleted'
        '${conflicts > 0 ? ', $conflicts conflict(s) resolved (newest wins)' : ''}'
        '${skipped > 0 ? ', $skipped left pending' : ''}.';
  }
}

/// Offline-first synchronisation between the local SQLite database and Supabase.
///
/// Strategy (documented in docs/ARCHITECTURE.md):
///   1. PULL user tables in FK order, then the shared catalog. Conflicts are resolved
///      last-write-wins by `updated_at`; an incoming newer row wins and cancels the
///      local queued edit, otherwise the dirty local row is kept for the push phase.
///   2. PUSH queued rows table-by-table in FK order (queue-driven, coalesced per row).
///      A queued row is cleared only if it was not edited again while the request ran.
///   3. `since` timestamps advance only after a fully successful run.
class SyncService {
  SyncService(this._db, this._gateway);

  final AppDatabase _db;
  final RemoteGateway _gateway;

  /// User tables in push order (parents first).
  static const List<String> userTables = [
    'customers',
    'repair_jobs',
    'repair_history',
    'device_connections',
    'downloads',
    'favorites',
    'audit_logs',
  ];

  /// Tables whose deletes are hard deletes on the server (no `deleted_at` column).
  static const Set<String> hardDeleteTables = {'favorites', 'downloads'};

  /// Tables that are append-only (never updated or deleted).
  static const Set<String> appendOnlyTables = {'audit_logs'};

  /// Tables without an `updated_at` column; their dirty flag is cleared by id only.
  static const Set<String> tablesWithoutUpdatedAt = {'favorites', 'audit_logs'};

  /// Shared catalog tables pulled from the server.
  static const List<String> catalogTables = [
    'brands',
    'processors',
    'devices',
    'device_processors',
    'firmware',
    'firmware_download_sources',
    'drivers',
    'servicing_tools',
    'tool_compatibility',
    'diagnostic_categories',
    'diagnostic_procedures',
    'repair_guides',
    'repair_guide_steps',
    'fault_codes',
    'announcements',
    'application_settings',
  ];

  static const int _batchSize = 200;

  Database get _d => _db.raw;

  Future<SyncResult> sync(
      {required String userId, String? since, bool full = false}) async {
    final startedAt = nowIso();
    if (!_gateway.isConfigured) {
      return SyncResult(
          ok: false,
          error: 'Supabase is not configured.',
          startedAt: startedAt);
    }
    if (_gateway.currentUserId == null || _gateway.currentUserId != userId) {
      return SyncResult(
          ok: false,
          error: 'Sign in with your online account before syncing.',
          startedAt: startedAt);
    }
    final effectiveSince = full ? null : since;
    var pulled = 0;
    var pushed = 0;
    var deleted = 0;
    var conflicts = 0;
    var skipped = 0;

    try {
      // ------------------------------------------------------------------ 1. PULL
      for (final table in userTables) {
        final remoteRows =
            await _gateway.pullUserRows(table, userId, since: effectiveSince);
        for (final row in remoteRows) {
          final outcome = await _applyRemoteUserRow(table, row, userId);
          pulled++;
          if (outcome == _ApplyOutcome.conflictResolved) conflicts++;
        }
        if (full && hardDeleteTables.contains(table)) {
          await _reconcileHardDeletes(
              table, userId, remoteRows.map((r) => asString(r['id'])).toSet());
        }
        if (table == 'favorites' &&
            effectiveSince != null &&
            remoteRows.isEmpty) {
          // Nothing changed remotely for favorites since the last run: no local action needed.
        }
      }

      for (final table in catalogTables) {
        final rows =
            await _gateway.pullCatalogRows(table, since: effectiveSince);
        await _db.applyRemoteCatalogRows(table, rows);
        pulled += rows.length;
      }

      // ------------------------------------------------------------------ 2. PUSH
      final queue = await _db.pendingQueue();
      // Group queue entries by table, preserving FIFO order within each table.
      final byTable = <String, List<Map<String, dynamic>>>{};
      for (final q in queue) {
        byTable.putIfAbsent(q['table_name'] as String, () => []).add(q);
      }
      final pushOrder = [...userTables, 'firmware'];
      for (final table in pushOrder) {
        final entries = byTable[table];
        if (entries == null || entries.isEmpty) continue;
        final result = await _pushTable(table, entries, userId);
        pushed += result.pushed;
        deleted += result.deleted;
        conflicts += result.newerRemoteWins;
        skipped += result.skipped;
      }
    } on RemoteException catch (e) {
      return SyncResult(
        ok: false,
        pushed: pushed,
        pulled: pulled,
        deleted: deleted,
        conflicts: conflicts,
        skipped: skipped,
        error: e.message,
        startedAt: startedAt,
      );
    } catch (e) {
      return SyncResult(
        ok: false,
        pushed: pushed,
        pulled: pulled,
        deleted: deleted,
        conflicts: conflicts,
        skipped: skipped,
        error: e.toString(),
        startedAt: startedAt,
      );
    }

    return SyncResult(
      ok: true,
      pushed: pushed,
      pulled: pulled,
      deleted: deleted,
      conflicts: conflicts,
      skipped: skipped,
      startedAt: startedAt,
    );
  }

  // --------------------------------------------------------------------------- pull helpers

  Future<_ApplyOutcome> _applyRemoteUserRow(
      String table, Map<String, dynamic> remote, String userId) async {
    if (table == 'favorites') {
      final id = asString(remote['id']);
      final local =
          await _d.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
      if (local.isEmpty) {
        // A pending local delete of this favorite must not be undone by the pull; it will be pushed.
        final pendingDelete = await _d.query('sync_queue',
            where: 'table_name = ? AND row_id = ? AND op = ?',
            whereArgs: [table, id, 'delete'],
            limit: 1);
        if (pendingDelete.isNotEmpty) return _ApplyOutcome.applied;
        await _d.insert(table, {
          'id': id,
          'user_id': asString(remote['user_id'], userId),
          'entity_type': asString(remote['entity_type']),
          'entity_id': asString(remote['entity_id']),
          'created_at': asString(remote['created_at'], nowIso()),
          'dirty': 0,
        });
      } else if (asBool(local.first['dirty'])) {
        await _d.update(table, {'dirty': 0}, where: 'id = ?', whereArgs: [id]);
        await _d.delete('sync_queue',
            where: 'table_name = ? AND row_id = ?', whereArgs: [table, id]);
      }
      return _ApplyOutcome.applied;
    }
    if (table == 'audit_logs') {
      final id = asString(remote['id']);
      final local = await _d.query(table,
          columns: ['id', 'dirty'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (local.isEmpty) {
        await _d.insert(table, {
          'id': id,
          'user_id': asString(remote['user_id'], userId),
          'action': asString(remote['action']),
          'entity_type': asStringOrNull(remote['entity_type']),
          'entity_id': asStringOrNull(remote['entity_id']),
          'details': encodeJson(remote['details'] ?? const <String, dynamic>{}),
          'created_at': asString(remote['created_at'], nowIso()),
          'dirty': 0,
        });
      } else if (asBool(local.first['dirty'])) {
        // The same immutable log row already exists remotely; nothing left to push.
        await _d.update(table, {'dirty': 0}, where: 'id = ?', whereArgs: [id]);
        await _d.delete('sync_queue',
            where: 'table_name = ? AND row_id = ?', whereArgs: [table, id]);
      }
      return _ApplyOutcome.applied;
    }

    final id = asString(remote['id']);
    final localRows =
        await _d.query(table, where: 'id = ?', whereArgs: [id], limit: 1);
    final remoteUpdated = asStringOrNull(remote['updated_at']);
    final mapped = _toLocalRow(table, remote, userId);
    if (localRows.isEmpty) {
      // A local hard delete that has not been pushed yet must not be undone by the pull.
      final pendingDelete = await _d.query('sync_queue',
          where: 'table_name = ? AND row_id = ? AND op = ?',
          whereArgs: [table, id, 'delete'],
          limit: 1);
      if (pendingDelete.isNotEmpty) return _ApplyOutcome.applied;
      await _d.insert(table, mapped);
      return _ApplyOutcome.applied;
    }
    final local = localRows.first;
    final localDirty = asBool(local['dirty']);
    final remoteWins = isNewer(remoteUpdated, local['updated_at']?.toString());
    if (remoteWins) {
      await _d.update(table, {...mapped, 'dirty': 0},
          where: 'id = ?', whereArgs: [id]);
      if (localDirty) {
        await _d.delete('sync_queue',
            where: 'table_name = ? AND row_id = ?', whereArgs: [table, id]);
        return _ApplyOutcome.conflictResolved;
      }
      return _ApplyOutcome.applied;
    }
    if (!localDirty) {
      // Local is identical or newer but clean (e.g. local clock ahead): accept remote so both converge.
      await _d.update(table, {...mapped, 'dirty': 0},
          where: 'id = ?', whereArgs: [id]);
    }
    return _ApplyOutcome.applied;
  }

  Map<String, dynamic> _toLocalRow(
      String table, Map<String, dynamic> remote, String userId) {
    Map<String, dynamic> m;
    switch (table) {
      case 'customers':
        m = {
          'id': asString(remote['id']),
          'user_id': asString(remote['user_id'], userId),
          'name': asString(remote['name']),
          'phone': asStringOrNull(remote['phone']),
          'email': asStringOrNull(remote['email']),
          'address': asStringOrNull(remote['address']),
          'notes': asStringOrNull(remote['notes']),
          'created_at': asString(remote['created_at'], nowIso()),
          'updated_at': asString(remote['updated_at'], nowIso()),
          'deleted_at': asStringOrNull(remote['deleted_at']),
          'dirty': 0,
        };
      case 'repair_jobs':
        m = {
          'id': asString(remote['id']),
          'user_id': asString(remote['user_id'], userId),
          'customer_id': asStringOrNull(remote['customer_id']),
          'device_label': asString(remote['device_label']),
          'brand': asStringOrNull(remote['brand']),
          'model': asStringOrNull(remote['model']),
          'imei_tail': asStringOrNull(remote['imei_tail']),
          'reported_issue': asStringOrNull(remote['reported_issue']),
          'diagnosis': asStringOrNull(remote['diagnosis']),
          'status': asString(remote['status'], 'intake'),
          'priority': asString(remote['priority'], 'normal'),
          'technician_notes': asStringOrNull(remote['technician_notes']),
          'estimated_cost': asDoubleOrNull(remote['estimated_cost']),
          'created_at': asString(remote['created_at'], nowIso()),
          'updated_at': asString(remote['updated_at'], nowIso()),
          'deleted_at': asStringOrNull(remote['deleted_at']),
          'dirty': 0,
        };
      case 'repair_history':
        m = {
          'id': asString(remote['id']),
          'user_id': asString(remote['user_id'], userId),
          'job_id': asStringOrNull(remote['job_id']),
          'action': asString(remote['action']),
          'details': asStringOrNull(remote['details']),
          'created_at': asString(remote['created_at'], nowIso()),
          'updated_at': asString(remote['updated_at'], nowIso()),
          'deleted_at': asStringOrNull(remote['deleted_at']),
          'dirty': 0,
        };
      case 'device_connections':
        m = {
          'id': asString(remote['id']),
          'user_id': asString(remote['user_id'], userId),
          'job_id': asStringOrNull(remote['job_id']),
          'device_label': asString(remote['device_label']),
          'vendor': asStringOrNull(remote['vendor']),
          'product': asStringOrNull(remote['product']),
          'manufacturer': asStringOrNull(remote['manufacturer']),
          'model': asStringOrNull(remote['model']),
          'codename': asStringOrNull(remote['codename']),
          'android_version': asStringOrNull(remote['android_version']),
          'build_number': asStringOrNull(remote['build_number']),
          'processor': asStringOrNull(remote['processor']),
          'connection_types':
              encodeJson(remote['connection_types'] ?? const []),
          'properties': encodeJson(remote['properties'] ?? const {}),
          'raw_usb': encodeJson(remote['raw_usb'] ?? const {}),
          'connected_at': asString(remote['connected_at'], nowIso()),
          'created_at': asString(remote['created_at'], nowIso()),
          'updated_at': asString(remote['updated_at'], nowIso()),
          'deleted_at': asStringOrNull(remote['deleted_at']),
          'dirty': 0,
        };
      case 'downloads':
        m = {
          'id': asString(remote['id']),
          'user_id': asString(remote['user_id'], userId),
          'kind': asString(remote['kind'], 'guide'),
          'entity_id': asStringOrNull(remote['entity_id']),
          'title': asString(remote['title']),
          'source_url': asStringOrNull(remote['source_url']),
          'status': asString(remote['status'], 'queued'),
          'bytes_received': asInt(remote['bytes_received']),
          'total_bytes': asIntOrNull(remote['total_bytes']),
          'checksum': asStringOrNull(remote['checksum']),
          'checksum_algorithm': asStringOrNull(remote['checksum_algorithm']),
          'checksum_verified': remote['checksum_verified'] == null
              ? null
              : (asBool(remote['checksum_verified']) ? 1 : 0),
          'error': asStringOrNull(remote['error']),
          'created_at': asString(remote['created_at'], nowIso()),
          'updated_at': asString(remote['updated_at'], nowIso()),
          'dirty': 0,
        };
      default:
        throw ArgumentError('Unsupported table $table');
    }
    if (m['user_id'] != userId) {
      // RLS should prevent this; never import another user's row.
      throw RemoteException('Server returned a row owned by another account.');
    }
    return m;
  }

  /// Removes clean local rows for tables with hard deletes that no longer exist remotely.
  Future<void> _reconcileHardDeletes(
      String table, String userId, Set<String> remoteIds) async {
    final localRows = await _d
        .query(table, where: 'user_id = ? AND dirty = 0', whereArgs: [userId]);
    for (final row in localRows) {
      final id = asString(row['id']);
      if (remoteIds.contains(id)) continue;
      final queued = await _d.query('sync_queue',
          where: 'table_name = ? AND row_id = ?',
          whereArgs: [table, id],
          limit: 1);
      if (queued.isNotEmpty) continue;
      await _d.delete(table,
          where: 'id = ? AND user_id = ?', whereArgs: [id, userId]);
    }
  }

  // --------------------------------------------------------------------------- push helpers

  Future<_PushOutcome> _pushTable(
      String table, List<Map<String, dynamic>> entries, String userId) async {
    final outcome = _PushOutcome();
    final isCatalog = table == 'firmware';
    // 1. Deletes first (hard-delete tables only).
    final deleteQueueIds = <int>[];
    final deleteRowIds = <String>[];
    for (final e in entries) {
      if (e['op'] == 'delete' && hardDeleteTables.contains(table)) {
        deleteRowIds.add(asString(e['row_id']));
        deleteQueueIds.add(asInt(e['id']));
      }
    }
    if (deleteRowIds.isNotEmpty) {
      await _gateway.deleteRows(table, deleteRowIds);
      await _db.removeQueueEntries(deleteQueueIds);
      outcome.deleted += deleteRowIds.length;
    }

    // 2. Upserts in batches.
    final pending = <_PushCandidate>[];
    for (final e in entries) {
      if (e['op'] == 'delete') {
        continue; // delete on a soft-delete table is not produced
      }
      final rowId = asString(e['row_id']);
      final rows =
          await _d.query(table, where: 'id = ?', whereArgs: [rowId], limit: 1);
      if (rows.isEmpty) {
        // Row vanished locally (hard-deleted) - nothing to push.
        await _db.removeQueueEntries([asInt(e['id'])]);
        continue;
      }
      final row = rows.first;
      if (!isCatalog && asString(row['user_id']) != userId) {
        outcome.skipped++;
        continue; // guest/other workspace row: keep queued until it is claimed
      }
      if (table == 'favorites' || table == 'downloads') {
        final owned = asString(row['user_id']);
        if (owned != userId) {
          outcome.skipped++;
          continue;
        }
      }
      pending
          .add(_PushCandidate(queueId: asInt(e['id']), rowId: rowId, row: row));
    }

    for (var i = 0; i < pending.length; i += _batchSize) {
      final batch = pending.sublist(
          i, i + _batchSize > pending.length ? pending.length : i + _batchSize);
      final payload = batch.map((c) => _toRemoteRow(table, c.row)).toList();
      final ignoreDuplicates = appendOnlyTables.contains(table);
      await _gateway.pushRows(table, payload,
          onConflict: 'id', ignoreDuplicates: ignoreDuplicates);
      outcome.pushed += batch.length;
      // Clear dirty flags only when the row was not edited again while the request ran.
      for (final c in batch) {
        final int cleared;
        if (tablesWithoutUpdatedAt.contains(table)) {
          // These rows have no updated_at; if the row changed or vanished during the push
          // its new queue entry is a different id and is left untouched for the next run.
          cleared = await _d.update(table, {'dirty': 0},
              where: 'id = ?', whereArgs: [c.rowId]);
        } else {
          // Clear only if the row was not edited again while the request was in flight.
          cleared = await _d.update(
            table,
            {'dirty': 0},
            where: 'id = ? AND updated_at = ?',
            whereArgs: [c.rowId, c.row['updated_at']],
          );
        }
        if (cleared > 0) {
          await _db.removeQueueEntries([c.queueId]);
        } else {
          // Edited during push: the newer edit re-queued itself, leave that entry for the next run.
          outcome.skipped++;
        }
      }
    }
    return outcome;
  }

  Map<String, dynamic> _toRemoteRow(String table, Map<String, dynamic> row) {
    final m = Map<String, dynamic>.from(row)..remove('dirty');
    switch (table) {
      case 'downloads':
        if (m['checksum_verified'] != null) {
          m['checksum_verified'] = asBool(m['checksum_verified']);
        }
        break;
      case 'firmware':
        m['verified'] = asBool(m['verified']);
        break;
      case 'customers':
      case 'repair_jobs':
      case 'repair_history':
      case 'device_connections':
      case 'favorites':
      case 'audit_logs':
        break;
    }
    if (table == 'audit_logs' && m['details'] is String) {
      m['details'] = asMap(m['details']);
    }
    return m;
  }
}

enum _ApplyOutcome { applied, conflictResolved }

class _PushOutcome {
  int pushed = 0;
  int deleted = 0;
  int skipped = 0;
  int newerRemoteWins = 0;
}

class _PushCandidate {
  _PushCandidate(
      {required this.queueId, required this.rowId, required this.row});
  final int queueId;
  final String rowId;
  final Map<String, dynamic> row;
}
