import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:phone_master_pro/data/local/catalog_repository.dart';
import 'package:phone_master_pro/data/local/workshop_repository.dart';
import 'package:phone_master_pro/data/models/common.dart';
import 'package:phone_master_pro/data/models/workshop_models.dart';
import 'package:phone_master_pro/data/remote/remote_gateway.dart';
import 'package:phone_master_pro/data/remote/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// In-memory stand-in for Supabase. Every call is recorded so tests can assert on ordering.
class FakeGateway implements RemoteGateway {
  FakeGateway({this.userId = 'acct-1'});

  String? userId;
  bool configured = true;

  /// table -> primary key -> row
  final Map<String, Map<String, Map<String, dynamic>>> tables = {};
  final List<String> calls = [];
  final List<String> pushOrder = [];

  /// When set, the next matching call throws this error.
  String? failTable;
  String failMethod = '';

  @override
  bool get isConfigured => configured;
  @override
  String? get currentUserId => userId;
  @override
  String? get currentUserEmail => userId == null ? null : 'tech@example.com';

  void _maybeFail(String method, String table) {
    if (failTable == table && failMethod == method) {
      failTable = null;
      throw RemoteException('Simulated network failure on $method $table');
    }
  }

  Map<String, Map<String, dynamic>> _table(String name) =>
      tables.putIfAbsent(name, () => {});

  Map<String, dynamic> putRemote(String table, Map<String, dynamic> row,
      {String key = 'id'}) {
    final copy = <String, dynamic>{
      for (final e in row.entries)
        if (e.key != 'dirty' && e.value != null) e.key: e.value
    };
    _table(table)[row[key] as String] = copy;
    return copy;
  }

  List<Map<String, dynamic>> remoteRows(String table) =>
      (_table(table).values.map((r) => Map<String, dynamic>.from(r)).toList());

  @override
  Future<RemoteUser> signIn(String email, String password) async =>
      RemoteUser(id: userId!, email: email);

  @override
  Future<SignUpOutcome> signUp(
          {required String email,
          required String password,
          required String fullName,
          required String workshopName}) async =>
      SignUpOutcome(
          user: RemoteUser(id: userId!, email: email, fullName: fullName),
          needsEmailConfirmation: false);

  @override
  Future<void> resetPassword(String email) async {}
  @override
  Future<void> signOut() async {}
  @override
  Future<bool> isAdmin() async => false;
  @override
  Future<Map<String, dynamic>?> fetchProfile() async => null;
  @override
  Future<void> updateProfile(
      {String? fullName, String? workshopName, String? phone}) async {}

  @override
  Future<void> pushRows(String table, List<Map<String, dynamic>> rows,
      {String onConflict = 'id', bool ignoreDuplicates = false}) async {
    calls.add('push:$table:${rows.length}');
    pushOrder.add(table);
    _maybeFail('push', table);
    for (final row in rows) {
      final key = row[onConflict] as String;
      final existing = _table(table)[key];
      if (existing != null && ignoreDuplicates) continue;
      final stored = Map<String, dynamic>.from(row);
      if (table == 'firmware') {
        // Pretend the server assigned a newer timestamp so other devices pull it.
        stored['updated_at'] = '2099-01-01T00:00:00.000Z';
      }
      _table(table)[key] = stored;
    }
  }

  @override
  Future<void> deleteRows(String table, List<String> ids) async {
    calls.add('delete:$table:${ids.length}');
    _maybeFail('delete', table);
    for (final id in ids) {
      _table(table).remove(id);
    }
  }

  String _ts(Map<String, dynamic> row) =>
      (row['updated_at'] ?? row['created_at'] ?? '').toString();

  @override
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
      {String? since}) async {
    calls.add('pull:$table');
    _maybeFail('pull', table);
    return _table(table)
        .values
        .where((r) => r['user_id'] == userId)
        .where((r) => since == null || _ts(r).compareTo(since) > 0)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
  }

  @override
  Future<List<Map<String, dynamic>>> pullCatalogRows(String table,
      {String? since}) async {
    _maybeFail('pull-catalog', table);
    return _table(table)
        .values
        .where((r) => since == null || _ts(r).compareTo(since) > 0)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
  }
}

Customer _customer(String id,
        {String userId = 'acct-1',
        String name = 'Asha Patil',
        String? updatedAt}) =>
    Customer(
      id: id,
      userId: userId,
      name: name,
      phone: '+91 98765 43210',
      createdAt: '2026-01-01T00:00:00.000Z',
      updatedAt: updatedAt ?? '2026-01-01T00:00:00.000Z',
    );

RepairJob _job(String id,
        {String userId = 'acct-1',
        String? customerId,
        String status = 'intake',
        String? updatedAt}) =>
    RepairJob(
      id: id,
      userId: userId,
      customerId: customerId,
      deviceLabel: 'Google Pixel 6',
      brand: 'Google',
      model: 'Pixel 6',
      imeiTail: '4821',
      reportedIssue: 'Bootloop after update',
      status: status,
      priority: 'normal',
      estimatedCost: 150,
      createdAt: '2026-01-01T00:00:00.000Z',
      updatedAt: updatedAt ?? '2026-01-01T00:00:00.000Z',
    );

void main() {
  late FakeGateway gw;
  late SyncService sync;

  setUp(() => gw = FakeGateway());

  Future<({AppDatabase db, CatalogRepository catalog, WorkshopRepository repo})>
      device({String? path}) async {
    final db = await openTestDb();
    return (
      db: db,
      catalog: CatalogRepository(db),
      repo: WorkshopRepository(db),
    );
  }

  test(
      'offline-first: queued rows push in FK order, clear the queue, and a second sync is a no-op',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.saveCustomer(_customer('c1'));
    await a.repo.saveJob(_job('j1', customerId: 'c1'));
    await a.repo.addHistory('acct-1', 'j1', 'created', 'Job created offline');
    await a.repo.toggleFavorite('acct-1', 'guide', 'bootloop-triage');
    await a.repo.addAudit('acct-1', 'workshop.opened',
        details: const {'source': 'test'});
    expect(await a.db.pendingCount(), 5);
    expect(gw.remoteRows('customers'), isEmpty);

    final first = await sync.sync(userId: 'acct-1');
    expect(first.ok, isTrue, reason: first.error);
    expect(first.pushed, 5);
    expect(first.conflicts, 0);
    expect(first.skipped, 0);
    expect(await a.db.pendingCount(), 0);
    // FK-safe push order for user tables (audit_logs after everything else it depends on).
    final order = gw.pushOrder.where((t) => t != 'firmware').toList();
    expect(order.indexOf('customers'), lessThan(order.indexOf('repair_jobs')));
    expect(order.indexOf('repair_jobs'),
        lessThan(order.indexOf('repair_history')));
    expect(order.indexOf('audit_logs'),
        greaterThan(order.indexOf('repair_history')));
    expect(gw.remoteRows('customers').single['name'], 'Asha Patil');
    expect(gw.remoteRows('repair_jobs').single['customer_id'], 'c1');
    expect(gw.remoteRows('favorites').single['entity_id'], 'bootloop-triage');
    // Audit details were sent as a structured object, not a JSON string.
    expect(gw.remoteRows('audit_logs').single['details'], {'source': 'test'});

    final before = gw.tables.map((k, v) => MapEntry(k, v.length));
    final second = await sync.sync(userId: 'acct-1');
    expect(second.ok, isTrue);
    expect(second.pushed, 0);
    expect(second.pulled,
        greaterThan(0)); // own rows are pulled back and recognised
    expect(gw.tables.map((k, v) => MapEntry(k, v.length)), before);
    expect(await a.db.pendingCount(), 0);
    // No duplicates locally either.
    expect(await a.repo.customers('acct-1'), hasLength(1));
    expect(await a.repo.jobs('acct-1'), hasLength(1));
    expect(await a.repo.recentHistory('acct-1'), hasLength(1));
    expect(await a.repo.favorites('acct-1'), hasLength(1));
    expect(await a.repo.auditLogs('acct-1'), hasLength(1));
    await a.db.close();
  });

  test(
      'records created offline survive an app restart (file database) and still sync',
      () async {
    final dir = await Directory.systemTemp.createTemp('pmp_sync_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/offline.db';
    sqfliteFfiInit();

    var db = await AppDatabase.open(
        factory: testDatabaseFactory, path: path, bundle: FileAssetBundle());
    var repo = WorkshopRepository(db);
    await repo.saveCustomer(_customer('c1'));
    await repo.saveJob(_job('j1', customerId: 'c1'));
    expect(await db.pendingCount(), 2);
    await db.close();

    db = await AppDatabase.open(
        factory: testDatabaseFactory, path: path, bundle: FileAssetBundle());
    repo = WorkshopRepository(db);
    expect((await repo.customers('acct-1')).single.name, 'Asha Patil');
    sync = SyncService(db, gw);
    final res = await sync.sync(userId: 'acct-1');
    expect(res.ok, isTrue, reason: res.error);
    expect(res.pushed, 2);
    expect(await db.pendingCount(), 0);
    expect(gw.remoteRows('customers').single['id'], 'c1');
    expect(gw.remoteRows('repair_jobs').single['id'], 'j1');
    await db.close();
  });

  test('second device pulls everything; soft deletes and edits propagate',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.saveCustomer(_customer('c1'));
    await a.repo.saveJob(_job('j1', customerId: 'c1'));
    await a.repo.addHistory('acct-1', 'j1', 'created', null);
    await a.repo.toggleFavorite('acct-1', 'device', 'pixel-6');
    expect((await sync.sync(userId: 'acct-1')).ok, isTrue);

    final b = await device();
    final syncB = SyncService(b.db, gw);
    final pull = await syncB.sync(userId: 'acct-1');
    expect(pull.ok, isTrue);
    expect(pull.pushed, 0);
    expect((await b.repo.customers('acct-1')).single.name, 'Asha Patil');
    expect((await b.repo.jobs('acct-1')).single.status, 'intake');
    expect(await b.repo.recentHistory('acct-1'), hasLength(1));
    expect(await b.repo.isFavorite('acct-1', 'device', 'pixel-6'), isTrue);
    expect(await b.db.pendingCount(), 0);

    // Device A edits the job and soft-deletes the customer, then syncs.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await a.repo.saveJob((await a.repo.jobById('j1'))!
        .copyWith(status: 'in_repair', updatedAt: nowIso()));
    await a.repo.deleteCustomer('c1', 'acct-1');
    final pushA = await sync.sync(userId: 'acct-1');
    expect(pushA.ok, isTrue, reason: pushA.error);
    expect(gw.remoteRows('customers').single['deleted_at'], isNotNull);
    expect(gw.remoteRows('repair_jobs').single['customer_id'], isNull);
    expect(gw.remoteRows('repair_jobs').single['status'], 'in_repair');

    // Device B pulls: customer disappears from active list, job is updated and unlinked.
    final pullB = await syncB.sync(userId: 'acct-1');
    expect(pullB.ok, isTrue, reason: pullB.error);
    expect(await b.repo.customers('acct-1'), isEmpty);
    final jobB = (await b.repo.jobs('acct-1')).single;
    expect(jobB.status, 'in_repair');
    expect(jobB.customerId, isNull);
    expect((await b.repo.jobs('acct-1')), hasLength(1));
    await a.db.close();
    await b.db.close();
  });

  test(
      'conflict handling: newer remote wins and cancels the queued edit; newer local edit is pushed',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.saveCustomer(_customer('c1',
        name: 'Original', updatedAt: '2026-01-01T00:00:00.000Z'));
    expect((await sync.sync(userId: 'acct-1')).ok, isTrue);

    // Remote copy is newer than a local edit.
    gw.putRemote('customers', {
      'id': 'c1',
      'user_id': 'acct-1',
      'name': 'Renamed on another device',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2099-01-01T00:00:00.000Z',
      'deleted_at': null,
    });
    await a.repo.saveCustomer((await a.repo.customerById('c1'))!.copyWith(
        name: 'Stale local edit', updatedAt: '2026-06-01T00:00:00.000Z'));
    expect(await a.db.pendingCount(), 1);

    final res = await sync.sync(userId: 'acct-1');
    expect(res.ok, isTrue, reason: res.error);
    expect(res.conflicts, 1);
    expect(res.pushed, 0);
    expect(await a.db.pendingCount(), 0);
    final local = (await a.repo.customerById('c1'))!;
    expect(local.name, 'Renamed on another device');
    expect(local.dirty, isFalse);
    expect(
        gw.remoteRows('customers').single['name'], 'Renamed on another device');

    // Local edit with a newer timestamp than the remote copy wins and is pushed.
    await a.repo.saveCustomer(local.copyWith(
        name: 'Fresh local edit', updatedAt: '2099-06-01T00:00:00.000Z'));
    final res2 = await sync.sync(userId: 'acct-1');
    expect(res2.ok, isTrue);
    expect(res2.pushed, 1);
    expect(res2.conflicts, 0);
    expect(gw.remoteRows('customers').single['name'], 'Fresh local edit');
    expect(await a.db.pendingCount(), 0);
    await a.db.close();
  });

  test(
      'hard deletes: favorites and downloads are removed remotely and not resurrected by the pull',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.toggleFavorite('acct-1', 'guide', 'adb-not-detected');
    await a.repo.saveDownload(DownloadRecord(
      id: 'dl1',
      userId: 'acct-1',
      kind: 'firmware_record',
      entityId: 'fw-1',
      title: 'Pixel 6 record',
      createdAt: '2026-01-01T00:00:00.000Z',
      updatedAt: '2026-01-01T00:00:00.000Z',
    ));
    expect((await sync.sync(userId: 'acct-1')).ok, isTrue);
    expect(gw.remoteRows('favorites'), hasLength(1));
    expect(gw.remoteRows('downloads'), hasLength(1));

    // Toggle off and delete download while offline.
    expect(await a.repo.toggleFavorite('acct-1', 'guide', 'adb-not-detected'),
        isFalse);
    await a.repo.deleteDownload('dl1', 'acct-1');
    final res = await sync.sync(userId: 'acct-1');
    expect(res.ok, isTrue, reason: res.error);
    expect(res.pushed, 0);
    expect(res.deleted, 2);
    expect(gw.remoteRows('favorites'), isEmpty);
    expect(gw.remoteRows('downloads'), isEmpty);
    expect(await a.repo.favorites('acct-1'), isEmpty);
    expect(await a.repo.downloads('acct-1'), isEmpty);
    expect(await a.db.pendingCount(), 0);

    // A full sync on a device that still had the rows removes the stale clean copies.
    final b = await device();
    final syncB = SyncService(b.db, gw);
    await b.repo.toggleFavorite('acct-1', 'guide', 'other');
    expect((await syncB.sync(userId: 'acct-1')).ok, isTrue);
    gw.deleteRows('favorites',
        [WorkshopRepository.favoriteId('acct-1', 'guide', 'other')]);
    final full = await syncB.sync(userId: 'acct-1', full: true);
    expect(full.ok, isTrue);
    expect(await b.repo.favorites('acct-1'), isEmpty);
    await a.db.close();
    await b.db.close();
  });

  test(
      'guest workspace rows are skipped until claimed, then pushed under the account',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.saveCustomer(
        _customer('gc1', userId: kGuestUserId, name: 'Guest walk-in'));
    await a.repo.saveJob(_job('gj1', userId: kGuestUserId, customerId: 'gc1'));
    await a.repo.toggleFavorite(kGuestUserId, 'guide', 'bootloop-triage');

    // Signing in does not silently upload guest rows that were never claimed.
    final first = await sync.sync(userId: 'acct-1');
    expect(first.ok, isTrue, reason: first.error);
    expect(first.skipped, 3);
    expect(first.pushed, 0);
    expect(gw.remoteRows('customers'), isEmpty);
    expect(await a.db.pendingCount(), 3);

    final moved = await a.repo.claimGuestData('acct-1');
    expect(moved, 3);
    final second = await sync.sync(userId: 'acct-1');
    expect(second.ok, isTrue, reason: second.error);
    expect(second.skipped, 0);
    expect(gw.remoteRows('customers').single['user_id'], 'acct-1');
    expect(gw.remoteRows('repair_jobs').single['customer_id'], 'gc1');
    expect(gw.remoteRows('favorites').single['entity_id'], 'bootloop-triage');
    expect(await a.db.pendingCount(), 0);
    await a.db.close();
  });

  test(
      'failures keep queued work intact and a retry succeeds without duplicates',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    await a.repo.saveCustomer(_customer('c1'));
    await a.repo.saveJob(_job('j1', customerId: 'c1'));
    await a.repo.toggleFavorite('acct-1', 'guide', 'bootloop-triage');

    gw.failTable = 'customers';
    gw.failMethod = 'push';
    final failed = await sync.sync(userId: 'acct-1');
    expect(failed.ok, isFalse);
    expect(failed.error, contains('Simulated network failure'));
    // rows before the failing table may have been pushed and cleared, the failed one remains queued
    expect(await a.db.pendingCount(), greaterThan(0));
    expect(gw.remoteRows('customers'), isEmpty);

    final retry = await sync.sync(userId: 'acct-1');
    expect(retry.ok, isTrue, reason: retry.error);
    expect(await a.db.pendingCount(), 0);
    expect(gw.remoteRows('customers'), hasLength(1));
    expect(gw.remoteRows('repair_jobs'), hasLength(1));
    expect(gw.remoteRows('favorites'), hasLength(1));

    // Pull failure leaves local data untouched.
    gw.failTable = 'repair_jobs';
    gw.failMethod = 'pull';
    final pullFailed = await sync.sync(userId: 'acct-1');
    expect(pullFailed.ok, isFalse);
    expect(await a.repo.jobs('acct-1'), hasLength(1));
    await a.db.close();
  });

  test('sync refuses to run when unconfigured or signed in as a different user',
      () async {
    final a = await device();
    final unconfigured = SyncService(a.db, const UnconfiguredGateway());
    final r1 = await unconfigured.sync(userId: 'acct-1');
    expect(r1.ok, isFalse);
    expect(r1.error, contains('not configured'));

    gw.userId = null;
    final r2 = await SyncService(a.db, gw).sync(userId: 'acct-1');
    expect(r2.ok, isFalse);
    expect(r2.error, contains('Sign in'));

    gw.userId = 'someone-else';
    final r3 = await SyncService(a.db, gw).sync(userId: 'acct-1');
    expect(r3.ok, isFalse);
    await a.db.close();
  });

  test('admin firmware edits sync to the catalog and reach other devices',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    final fw = (await a.catalog.firmwareList()).first;
    await a.catalog.saveFirmware(fw.copyWith(
        releaseNotes: 'Admin note from device A', updatedAt: nowIso()));
    final res = await sync.sync(userId: 'acct-1');
    expect(res.ok, isTrue, reason: res.error);
    expect(res.pushed, 1);
    expect(await a.db.pendingCount(), 0);
    final stored = gw.remoteRows('firmware').single;
    expect(stored['release_notes'], 'Admin note from device A');
    expect(stored['verified'], isTrue); // sent as a JSON bool, not 1/0
    expect(stored['updated_at'], '2099-01-01T00:00:00.000Z');

    final b = await device();
    final resB = await SyncService(b.db, gw).sync(userId: 'acct-1');
    expect(resB.ok, isTrue, reason: resB.error);
    final fwB = await b.catalog.firmwareById(fw.id);
    expect(fwB!.releaseNotes, 'Admin note from device A');
    expect(fwB.verified, isTrue);
    expect(fwB.dirty, isFalse);
    await a.db.close();
    await b.db.close();
  });

  test(
      'pulling a remote row owned by someone else is rejected (RLS defence in depth)',
      () async {
    final a = await device();
    sync = SyncService(a.db, gw);
    gw.putRemote('customers', {
      'id': 'evil',
      'user_id': 'acct-1',
      'name': 'Mismatch',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
    });
    // Simulate a broken server/RLS returning a row attributed to another account.
    gw.tables['customers']!['evil']!['user_id'] = 'victim';
    // The gateway filters by user, so force the row through to exercise the client guard.
    final leaky = _LeakyGateway(gw);
    final res = await SyncService(a.db, leaky).sync(userId: 'acct-1');
    expect(res.ok, isFalse);
    expect(res.error, contains('another account'));
    expect(await a.repo.customers('acct-1'), isEmpty);
    await a.db.close();
  });
}

/// Deliberately misbehaving gateway that ignores the userId filter for one row.
class _LeakyGateway extends FakeGateway {
  _LeakyGateway(this._inner);
  final FakeGateway _inner;

  @override
  bool get isConfigured => true;
  @override
  String? get currentUserId => 'acct-1';
  @override
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
      {String? since}) async {
    if (table == 'customers') {
      return _inner.remoteRows('customers');
    }
    return const [];
  }
}
