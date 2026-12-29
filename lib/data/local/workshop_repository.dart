import '../../core/ids.dart';
import '../models/common.dart';
import '../models/workshop_models.dart';
import 'app_database.dart';

/// User-owned workshop data: customers, repair jobs, history, connected-device records,
/// downloads, favorites, audit trail and local diagnostic sessions.
///
/// Every mutation writes SQLite first and records a coalesced entry in `sync_queue`,
/// so the app works offline and the sync engine can push exactly the pending rows later.
class WorkshopRepository {
  WorkshopRepository(this._db);

  final AppDatabase _db;

  Database get _d => _db.raw;

  // --------------------------------------------------------------------------- customers

  Future<List<Customer>> customers(String userId) async {
    final rows = await _d.query(
      'customers',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer?> customerById(String id) async {
    final rows =
        await _d.query('customers', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Customer.fromMap(rows.first);
  }

  Future<void> saveCustomer(Customer customer) async {
    await _d.transaction((txn) async {
      await txn.insert('customers', customer.copyWith(dirty: true).toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await _db.enqueue(txn, 'customers', customer.id, 'upsert');
    });
  }

  /// Soft-deletes a customer, unlinks their jobs (like the remote `on delete set null`)
  /// and queues everything for sync.
  Future<void> deleteCustomer(String id, String userId) async {
    final now = nowIso();
    await _d.transaction((txn) async {
      await txn.update(
        'customers',
        {'deleted_at': now, 'updated_at': now, 'dirty': 1},
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, userId],
      );
      await _db.enqueue(txn, 'customers', id, 'upsert');
      final affected = await txn.query('repair_jobs',
          columns: ['id'],
          where: 'customer_id = ? AND user_id = ?',
          whereArgs: [id, userId]);
      for (final row in affected) {
        final jobId = row['id'] as String;
        await txn.update(
          'repair_jobs',
          {'customer_id': null, 'updated_at': now, 'dirty': 1},
          where: 'id = ?',
          whereArgs: [jobId],
        );
        await _db.enqueue(txn, 'repair_jobs', jobId, 'upsert');
      }
      await _insertAudit(
          txn, userId, 'customer.delete', 'customer', id, {'name': 'deleted'});
    });
  }

  // --------------------------------------------------------------------------- repair jobs

  Future<List<RepairJob>> jobs(String userId,
      {String? status, String? query}) async {
    final where = <String>['user_id = ?', 'deleted_at IS NULL'];
    final args = <Object?>[userId];
    if (status != null && status.isNotEmpty) {
      where.add('status = ?');
      args.add(status);
    }
    final rows = await _d.query(
      'repair_jobs',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'updated_at DESC',
    );
    var list = rows.map(RepairJob.fromMap).toList();
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      list = list
          .where((j) =>
              j.deviceLabel.toLowerCase().contains(q) ||
              (j.brand ?? '').toLowerCase().contains(q) ||
              (j.model ?? '').toLowerCase().contains(q) ||
              (j.reportedIssue ?? '').toLowerCase().contains(q) ||
              (j.customerId ?? '').toLowerCase().contains(q) ||
              (j.imeiTail ?? '').contains(q))
          .toList();
    }
    return list;
  }

  Future<RepairJob?> jobById(String id) async {
    final rows = await _d.query('repair_jobs',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : RepairJob.fromMap(rows.first);
  }

  Future<Map<String, int>> jobCountsByStatus(String userId) async {
    final rows = await _d.rawQuery(
      'SELECT status, COUNT(*) AS c FROM repair_jobs WHERE user_id = ? AND deleted_at IS NULL GROUP BY status',
      [userId],
    );
    return {for (final r in rows) r['status'] as String: asInt(r['c'])};
  }

  Future<void> saveJob(RepairJob job) async {
    await _d.transaction((txn) async {
      await txn.insert('repair_jobs', job.copyWith(dirty: true).toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await _db.enqueue(txn, 'repair_jobs', job.id, 'upsert');
    });
  }

  Future<void> deleteJob(String id, String userId) async {
    final now = nowIso();
    await _d.transaction((txn) async {
      await txn.update(
        'repair_jobs',
        {'deleted_at': now, 'updated_at': now, 'dirty': 1},
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, userId],
      );
      await _db.enqueue(txn, 'repair_jobs', id, 'upsert');
      await _insertAudit(txn, userId, 'job.delete', 'repair_job', id, const {});
    });
  }

  Future<void> addHistory(
      String userId, String? jobId, String action, String? details) async {
    final now = nowIso();
    final entry = RepairHistoryEntry(
      id: newId(),
      userId: userId,
      jobId: jobId,
      action: action,
      details: details,
      createdAt: now,
      updatedAt: now,
      dirty: true,
    );
    await _d.transaction((txn) async {
      await txn.insert('repair_history', entry.toDbMap());
      await _db.enqueue(txn, 'repair_history', entry.id, 'upsert');
    });
  }

  Future<List<RepairHistoryEntry>> historyForJob(String jobId) async {
    final rows = await _d.query(
      'repair_history',
      where: 'job_id = ? AND deleted_at IS NULL',
      whereArgs: [jobId],
      orderBy: 'created_at DESC',
    );
    return rows.map(RepairHistoryEntry.fromMap).toList();
  }

  Future<List<RepairHistoryEntry>> recentHistory(String userId,
      {int limit = 100}) async {
    final rows = await _d.query(
      'repair_history',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(RepairHistoryEntry.fromMap).toList();
  }

  // --------------------------------------------------------------------------- device connections

  Future<List<DeviceConnection>> connections(String userId,
      {int limit = 100}) async {
    final rows = await _d.query(
      'device_connections',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: [userId],
      orderBy: 'connected_at DESC',
      limit: limit,
    );
    return rows.map(DeviceConnection.fromMap).toList();
  }

  Future<void> saveConnection(DeviceConnection conn) async {
    await _d.transaction((txn) async {
      await txn.insert('device_connections', conn.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await _db.enqueue(txn, 'device_connections', conn.id, 'upsert');
      await _insertAudit(
          txn, conn.userId, 'device.connect', 'device_connection', conn.id, {
        'label': conn.deviceLabel,
        'types': conn.connectionTypes,
      });
    });
  }

  Future<void> deleteConnection(String id, String userId) async {
    final now = nowIso();
    await _d.transaction((txn) async {
      await txn.update(
        'device_connections',
        {'deleted_at': now, 'updated_at': now, 'dirty': 1},
        where: 'id = ? AND user_id = ?',
        whereArgs: [id, userId],
      );
      await _db.enqueue(txn, 'device_connections', id, 'upsert');
    });
  }

  // --------------------------------------------------------------------------- downloads

  Future<List<DownloadRecord>> downloads(String userId) async {
    final rows = await _d.query('downloads',
        where: 'user_id = ?', whereArgs: [userId], orderBy: 'created_at DESC');
    return rows.map(DownloadRecord.fromMap).toList();
  }

  Future<void> saveDownload(DownloadRecord record) async {
    await _d.transaction((txn) async {
      await txn.insert('downloads', record.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      await _db.enqueue(txn, 'downloads', record.id, 'upsert');
    });
  }

  Future<void> deleteDownload(String id, String userId) async {
    await _d.transaction((txn) async {
      await txn.delete('downloads',
          where: 'id = ? AND user_id = ?', whereArgs: [id, userId]);
      await _db.enqueue(txn, 'downloads', id, 'delete');
    });
  }

  // --------------------------------------------------------------------------- favorites

  static String favoriteId(String userId, String entityType, String entityId) =>
      deterministicId('favorite', '$userId|$entityType|$entityId');

  Future<List<Favorite>> favorites(String userId) async {
    final rows = await _d.query('favorites',
        where: 'user_id = ?', whereArgs: [userId], orderBy: 'created_at DESC');
    return rows.map(Favorite.fromMap).toList();
  }

  Future<bool> isFavorite(
      String userId, String entityType, String entityId) async {
    final id = favoriteId(userId, entityType, entityId);
    final rows = await _d.query('favorites',
        columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isNotEmpty;
  }

  /// Adds or removes a favorite. Returns true when the entity is now a favorite.
  Future<bool> toggleFavorite(
      String userId, String entityType, String entityId) async {
    final id = favoriteId(userId, entityType, entityId);
    var added = false;
    await _d.transaction((txn) async {
      final existing = await txn.query('favorites',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (existing.isNotEmpty) {
        await txn.delete('favorites', where: 'id = ?', whereArgs: [id]);
        await _db.enqueue(txn, 'favorites', id, 'delete');
        added = false;
      } else {
        await txn.insert('favorites', {
          'id': id,
          'user_id': userId,
          'entity_type': entityType,
          'entity_id': entityId,
          'created_at': nowIso(),
          'dirty': 1,
        });
        await _db.enqueue(txn, 'favorites', id, 'upsert');
        added = true;
      }
    });
    return added;
  }

  // --------------------------------------------------------------------------- audit log

  Future<void> _insertAudit(
    DatabaseExecutor txn,
    String userId,
    String action,
    String? entityType,
    String? entityId,
    Map<String, dynamic> details,
  ) async {
    final entry = AuditLog(
      id: newId(),
      userId: userId,
      action: action,
      entityType: entityType,
      entityId: entityId,
      details: details,
      createdAt: nowIso(),
    );
    await txn.insert('audit_logs', entry.toDbMap());
    await _db.enqueue(txn, 'audit_logs', entry.id, 'upsert');
  }

  Future<void> addAudit(String userId, String action,
      {String? entityType,
      String? entityId,
      Map<String, dynamic> details = const {}}) async {
    await _d.transaction((txn) async {
      await _insertAudit(txn, userId, action, entityType, entityId, details);
    });
  }

  Future<List<AuditLog>> auditLogs(String userId, {int limit = 100}) async {
    final rows = await _d.query('audit_logs',
        where: 'user_id = ?',
        whereArgs: [userId],
        orderBy: 'created_at DESC',
        limit: limit);
    return rows.map(AuditLog.fromMap).toList();
  }

  // --------------------------------------------------------------------------- diagnostic sessions (local only)

  Future<void> saveDiagnosticSession(DiagnosticSession session) async {
    await _d.insert('diagnostic_sessions', session.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<DiagnosticSession>> diagnosticSessions(String userId,
      {int limit = 50}) async {
    final rows = await _d.query(
      'diagnostic_sessions',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(DiagnosticSession.fromMap).toList();
  }

  Future<DiagnosticSession?> sessionById(String id) async {
    final rows = await _d.query('diagnostic_sessions',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : DiagnosticSession.fromMap(rows.first);
  }

  // --------------------------------------------------------------------------- guest data / claim

  static const List<String> _userTables = [
    'customers',
    'repair_jobs',
    'repair_history',
    'device_connections',
    'downloads',
    'favorites',
    'audit_logs',
  ];

  /// Counts of rows created in the offline guest workspace (not yet attached to an account).
  Future<Map<String, int>> guestDataSummary() async {
    final out = <String, int>{};
    for (final table in [..._userTables, 'diagnostic_sessions']) {
      final rows = await _d.rawQuery(
          'SELECT COUNT(*) AS c FROM $table WHERE user_id = ?', [kGuestUserId]);
      final c = asInt(rows.first['c']);
      if (c > 0) out[table] = c;
    }
    return out;
  }

  /// Moves all guest workspace rows to [newUserId] and queues them for sync.
  /// Favorites are re-keyed deterministically; duplicates already present in the account are dropped.
  Future<int> claimGuestData(String newUserId) async {
    final now = nowIso();
    var moved = 0;
    await _d.transaction((txn) async {
      for (final table in [
        'customers',
        'repair_jobs',
        'repair_history',
        'device_connections',
        'downloads'
      ]) {
        final rows = await txn
            .query(table, where: 'user_id = ?', whereArgs: [kGuestUserId]);
        for (final r in rows) {
          final id = r['id'] as String;
          await txn.update(
            table,
            {'user_id': newUserId, 'updated_at': now, 'dirty': 1},
            where: 'id = ?',
            whereArgs: [id],
          );
          await _db.enqueue(txn, table, id, 'upsert');
          moved++;
        }
      }
      // Favorites need fresh deterministic ids for the new owner.
      final favs = await txn
          .query('favorites', where: 'user_id = ?', whereArgs: [kGuestUserId]);
      for (final f in favs) {
        final oldId = f['id'] as String;
        final newFavId = favoriteId(
            newUserId, f['entity_type'] as String, f['entity_id'] as String);
        await txn.delete('favorites', where: 'id = ?', whereArgs: [oldId]);
        await _db.enqueue(txn, 'favorites', oldId, 'delete');
        final clash = await txn.query('favorites',
            where: 'id = ?', whereArgs: [newFavId], limit: 1);
        if (clash.isEmpty) {
          await txn.insert('favorites', {
            ...f,
            'id': newFavId,
            'user_id': newUserId,
            'dirty': 1,
          });
          await _db.enqueue(txn, 'favorites', newFavId, 'upsert');
          moved++;
        }
      }
      // Audit logs keep their own ids.
      final logs = await txn
          .query('audit_logs', where: 'user_id = ?', whereArgs: [kGuestUserId]);
      for (final log in logs) {
        final id = log['id'] as String;
        await txn.update('audit_logs', {'user_id': newUserId, 'dirty': 1},
            where: 'id = ?', whereArgs: [id]);
        await _db.enqueue(txn, 'audit_logs', id, 'upsert');
        moved++;
      }
      // Diagnostic sessions are local-only; just re-owner them.
      await txn.update('diagnostic_sessions', {'user_id': newUserId},
          where: 'user_id = ?', whereArgs: [kGuestUserId]);
    });
    return moved;
  }
}
