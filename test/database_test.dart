import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:phone_master_pro/data/local/catalog_repository.dart';
import 'package:phone_master_pro/data/local/workshop_repository.dart';
import 'package:phone_master_pro/data/models/common.dart';
import 'package:phone_master_pro/data/models/workshop_models.dart';

import 'helpers.dart';

Customer _customer(String id,
        {String userId = 'user-1', String name = 'Asha'}) =>
    Customer(
      id: id,
      userId: userId,
      name: name,
      phone: '+91 98765 43210',
      createdAt: nowIso(),
      updatedAt: nowIso(),
    );

RepairJob _job(String id, {String userId = 'user-1', String? customerId}) =>
    RepairJob(
      id: id,
      userId: userId,
      customerId: customerId,
      deviceLabel: 'Pixel 6',
      brand: 'Google',
      model: 'Pixel 6',
      imeiTail: '4821',
      reportedIssue: 'No display after drop',
      status: 'diagnosing',
      priority: 'high',
      estimatedCost: 120,
      createdAt: nowIso(),
      updatedAt: nowIso(),
    );

void main() {
  late AppDatabase db;
  late CatalogRepository catalog;
  late WorkshopRepository workshop;

  setUp(() async {
    db = await openTestDb();
    catalog = CatalogRepository(db);
    workshop = WorkshopRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('database seeding', () {
    test('bundled catalog loads the expected verified records', () async {
      final counts = await catalog.counts();
      expect(counts.brands, 12);
      expect(counts.processors, 19);
      expect(counts.devices, 11);
      expect(counts.firmware, 4);
      expect(counts.procedures, 13);
      expect(counts.guides, 18);
      expect(counts.drivers, 7);
      expect(counts.tools, 5);
      expect(counts.faultCodes, 8);
      expect(counts.unlocking, 5);

      final tables = await db.raw
          .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
      final names = tables.map((r) => r['name'] as String).toSet();
      for (final t in [
        'diagnostic_procedures',
        'repair_guides',
        'repair_guide_steps',
        'firmware',
        'firmware_download_sources',
        'drivers',
        'servicing_tools',
        'tool_compatibility',
        'diagnostic_categories',
        'fault_codes',
        'announcements',
        'application_settings',
        'unlocking_workflows',
        'customers',
        'repair_jobs',
        'repair_history',
        'device_connections',
        'downloads',
        'favorites',
        'audit_logs',
        'diagnostic_sessions',
        'sync_queue',
        'kv',
      ]) {
        expect(names, contains(t), reason: 'missing table $t');
      }
      final steps =
          await db.raw.rawQuery('SELECT COUNT(*) AS c FROM repair_guide_steps');
      expect(steps.first['c'], 115);
    });

    test('seed is idempotent and persists between opens (file database)',
        () async {
      final dir = await Directory.systemTemp.createTemp('pmp_db_test');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/app.db';

      var fileDb = await AppDatabase.open(
          factory: testDatabaseFactory, path: path, bundle: FileAssetBundle());
      final first = await CatalogRepository(fileDb).counts();
      await fileDb.close();

      fileDb = await AppDatabase.open(
          factory: testDatabaseFactory, path: path, bundle: FileAssetBundle());
      final second = await CatalogRepository(fileDb).counts();
      await fileDb.close();
      expect(second.processors, first.processors);
      expect(second.guides, first.guides);
      expect(second.firmware, first.firmware);
      expect(second.procedures, first.procedures);
    });

    test('application_settings rows are seeded without an id column error',
        () async {
      final settings = await catalog.settings();
      expect(settings, isNotEmpty);
      expect(
          settings.map((s) => s.key),
          containsAll([
            'catalog_version',
            'safety_notice',
            'on_device_flashing_supported'
          ]));
    });
  });

  group('catalog repository', () {
    test('device <-> processor relations', () async {
      final devices = await catalog.devices();
      final pixel = devices.firstWhere((d) => (d.codename ?? '') == 'oriole');
      final cpus = await catalog.processorsForDevice(pixel.id);
      expect(cpus, isNotEmpty);
      expect(cpus.first.marketingName, contains('Tensor'));
      final back = await catalog.devicesForProcessor(cpus.first.id);
      expect(back.map((d) => d.id), contains(pixel.id));
      expect(pixel.verified, isTrue);
    });

    test('firmware records are verified with official source metadata',
        () async {
      final firmware = await catalog.firmwareList();
      expect(firmware, hasLength(4));
      for (final f in firmware) {
        expect(f.sourceType, 'official_page');
        expect(f.verificationStatus, 'official_source');
        expect(f.verified, isTrue);
        expect(f.sourceUrl, startsWith('https://'));
        expect(Uri.tryParse(f.sourceUrl)?.host, isNotEmpty);
      }
      expect(await catalog.firmwareSources(), isNotEmpty);
    });

    test('guides have ordered steps; procedures have valid decision trees',
        () async {
      final guides = await catalog.guides();
      expect(guides, hasLength(18));
      final first = guides.first;
      final steps = await catalog.stepsForGuide(first.id);
      expect(steps, isNotEmpty);
      for (var i = 1; i < steps.length; i++) {
        expect(
            steps[i].stepOrder, greaterThanOrEqualTo(steps[i - 1].stepOrder));
      }
      final cat = first.category;
      expect(
          (await catalog.guides(category: cat)).every((g) => g.category == cat),
          isTrue);
      final searched = await catalog.guides(query: 'bootloop');
      expect(searched, isNotEmpty);

      final procedures = await catalog.diagnosticProcedures();
      expect(procedures, hasLength(13));
      final p = await catalog.procedureBySlug(procedures.first.slug);
      expect(p, isNotNull);
      expect(
          p!.decisionTree.nodes[p.decisionTree.start]?.checkpoint, isNotNull);
      expect((await catalog.diagnosticCategories()).length, 11);
    });

    test('unlocking workflows are local reference content only', () async {
      final workflows = await catalog.unlockingWorkflows();
      expect(workflows, hasLength(5));
      for (final w in workflows) {
        expect(w.eligibility, isNotEmpty);
        expect(w.requirements, isNotEmpty);
        expect(w.steps, isNotEmpty);
        expect(w.warnings, isNotEmpty);
      }
    });

    test('offline search finds devices, processors, guides and fault codes',
        () async {
      expect(await catalog.search('p'), isEmpty);
      final hits = await catalog.search('pixel');
      expect(hits.map((h) => h.type), containsAll(['device', 'firmware']));
      final boot = await catalog.search('bootloop');
      expect(boot.map((h) => h.type), contains('guide'));
      expect(boot.map((h) => h.type), contains('diagnostic'));
      final snap = await catalog.search('snapdragon');
      expect(snap.any((h) => h.type == 'processor'), isTrue);
      final faults = await catalog.search('charging');
      expect(faults, isNotEmpty);
    });

    test('admin firmware edits: save, archive and restore', () async {
      final original = (await catalog.firmwareList()).first;
      final edited = original.copyWith(
        releaseNotes: 'Updated by admin',
        updatedAt: nowIso(),
      );
      await catalog.saveFirmware(edited);
      final saved = await catalog.firmwareById(original.id);
      expect(saved!.releaseNotes, 'Updated by admin');
      expect(saved.dirty, isTrue);
      expect((await catalog.firmwareList()).map((f) => f.id),
          contains(original.id));
      // Re-seeding never overwrites a locally edited dirty firmware row.
      await db.seedFromJson(loadSeedJson());
      expect((await catalog.firmwareById(original.id))!.releaseNotes,
          'Updated by admin');

      await catalog.softDeleteFirmware(original.id);
      expect(await catalog.firmwareList(), hasLength(3));
      expect(await catalog.firmwareList(includeDeleted: true), hasLength(4));
      expect(
          (await catalog.firmwareList(includeDeleted: true))
              .firstWhere((f) => f.id == original.id)
              .deletedAt,
          isNotNull);

      await catalog.restoreFirmware(original.id);
      expect(await catalog.firmwareList(), hasLength(4));
      final queue = await db.pendingQueue();
      expect(queue.where((q) => q['table_name'] == 'firmware').length, 1);
    });

    test('all required official URLs are https', () async {
      for (final d in await catalog.drivers()) {
        expect(d.officialUrl, startsWith('https://'), reason: d.name);
      }
      for (final t in await catalog.tools()) {
        expect(t.officialUrl, startsWith('https://'), reason: t.name);
      }
      for (final s in await catalog.firmwareSources()) {
        expect(s.url, startsWith('https://'), reason: s.title);
      }
      for (final w in await catalog.unlockingWorkflows()) {
        if (w.officialUrl != null) {
          expect(w.officialUrl, startsWith('https://'), reason: w.title);
        }
      }
    });
  });

  group('workshop repository (offline)', () {
    test('customer and job CRUD writes local rows and coalesced queue entries',
        () async {
      const uid = 'user-1';
      await workshop.saveCustomer(_customer('c1', userId: uid));
      expect((await workshop.customers(uid)).single.name, 'Asha');

      final job = _job('j1', userId: uid, customerId: 'c1');
      await workshop.saveJob(job);
      await workshop.saveJob(job.copyWith(status: 'in_repair'));
      // Second save coalesces into a single queue entry.
      final jobsQueue =
          (await db.pendingQueue()).where((q) => q['row_id'] == 'j1');
      expect(jobsQueue, hasLength(1));
      expect((await workshop.jobById('j1'))!.status, 'in_repair');
      expect(await workshop.jobCountsByStatus(uid), {'in_repair': 1});
      expect((await workshop.jobs(uid, status: 'in_repair')), hasLength(1));
      expect((await workshop.jobs(uid, query: 'pixel')), hasLength(1));
      expect((await workshop.jobs(uid, query: 'nothing')), isEmpty);

      await workshop.addHistory(
          uid, 'j1', 'status_changed', 'diagnosing -> in_repair');
      expect(
          (await workshop.historyForJob('j1')).single.action, 'status_changed');
      expect(await workshop.recentHistory(uid), hasLength(1));

      // Soft delete customer unlinks the job and queues both rows.
      await workshop.deleteCustomer('c1', uid);
      expect((await workshop.customers(uid)), isEmpty);
      expect((await workshop.customerById('c1'))!.deletedAt, isNotNull);
      expect((await workshop.jobById('j1'))!.customerId, isNull);
      final queueTables =
          (await db.pendingQueue()).map((q) => q['table_name']).toList();
      expect(queueTables.where((t) => t == 'customers'), hasLength(1));
      expect(queueTables.where((t) => t == 'audit_logs'), hasLength(1));

      await workshop.deleteJob('j1', uid);
      expect(await workshop.jobs(uid), isEmpty);
      expect(
          (await db.raw.query('repair_jobs', where: "id = 'j1'"))
              .single['deleted_at'],
          isNotNull);

      // Other users never see these rows.
      expect(await workshop.jobs('someone-else'), isEmpty);
    });

    test('favorites use deterministic ids and toggle cleanly', () async {
      const uid = 'user-1';
      final added =
          await workshop.toggleFavorite(uid, 'guide', 'snapdragon-bootloop');
      expect(added, isTrue);
      expect(await workshop.isFavorite(uid, 'guide', 'snapdragon-bootloop'),
          isTrue);
      final fav = (await workshop.favorites(uid)).single;
      expect(fav.id,
          WorkshopRepository.favoriteId(uid, 'guide', 'snapdragon-bootloop'));
      expect(
          RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
              .hasMatch(fav.id),
          isTrue);

      final removed =
          await workshop.toggleFavorite(uid, 'guide', 'snapdragon-bootloop');
      expect(removed, isFalse);
      expect(await workshop.favorites(uid), isEmpty);
      final queued = (await db.pendingQueue()).single;
      expect(queued['op'], 'delete');
      expect(queued['row_id'], fav.id);
    });

    test('device connections, downloads and audit logs', () async {
      const uid = 'user-1';
      final conn = DeviceConnection(
        id: 'conn-1',
        userId: uid,
        deviceLabel: 'Pixel 6 (oriole)',
        vendor: 'Google',
        product: 'Pixel 6',
        manufacturer: 'Google',
        model: 'Pixel 6',
        codename: 'oriole',
        androidVersion: '14',
        buildNumber: 'AP2A.240605.024',
        processor: 'Tensor G1',
        connectionTypes: const ['adb', 'mtp'],
        properties: const {'ro.product.model': 'Pixel 6'},
        rawUsb: const {'vendorId': 6353},
        connectedAt: nowIso(),
        createdAt: nowIso(),
        updatedAt: nowIso(),
      );
      await workshop.saveConnection(conn);
      final loaded = (await workshop.connections(uid)).single;
      expect(loaded.connectionTypes, ['adb', 'mtp']);
      expect(loaded.properties['ro.product.model'], 'Pixel 6');
      await workshop.deleteConnection('conn-1', uid);
      expect(await workshop.connections(uid), isEmpty);

      final dl = DownloadRecord(
        id: 'dl-1',
        userId: uid,
        kind: 'firmware_record',
        entityId: 'fw-1',
        title: 'Pixel 6 firmware info',
        status: 'saved_for_workstation',
        createdAt: nowIso(),
        updatedAt: nowIso(),
      );
      await workshop.saveDownload(dl);
      expect((await workshop.downloads(uid)).single.title,
          'Pixel 6 firmware info');
      await workshop.deleteDownload('dl-1', uid);
      expect(await workshop.downloads(uid), isEmpty);
      expect((await workshop.downloads(uid)), isEmpty);

      await workshop.addAudit(uid, 'test.event',
          entityType: 'x', details: const {'a': 1});
      final logs = await workshop.auditLogs(uid);
      expect(logs.any((l) => l.action == 'test.event' && l.details['a'] == 1),
          isTrue);
      expect(
          (await db.pendingQueue()).any(
              (q) => q['op'] == 'delete' && q['table_name'] == 'downloads'),
          isTrue);
    });

    test('diagnostic sessions are stored locally and never queued', () async {
      final now = nowIso();
      await workshop.saveDiagnosticSession(DiagnosticSession(
        id: 's1',
        userId: kGuestUserId,
        procedureId: 'p1',
        procedureSlug: 'bootloop',
        procedureTitle: 'Bootloop',
        outcomeNode: 'out',
        outcomeTitle: 'Check battery',
        requiresFlash: false,
        createdAt: now,
        updatedAt: now,
      ));
      expect((await workshop.sessionById('s1'))!.outcomeTitle, 'Check battery');
      expect(await workshop.diagnosticSessions(kGuestUserId), hasLength(1));
      expect(await db.pendingCount(), 0);
    });

    test('guest data summary and claim moves rows to the online account',
        () async {
      await workshop.saveCustomer(
          _customer('gc1', userId: kGuestUserId, name: 'Guest Customer'));
      await workshop
          .saveJob(_job('gj1', userId: kGuestUserId, customerId: 'gc1'));
      await workshop.addHistory(kGuestUserId, 'gj1', 'created', null);
      await workshop.toggleFavorite(kGuestUserId, 'guide', 'bootloop');
      // Claiming twice must not lose or duplicate anything.
      final summary = await workshop.guestDataSummary();
      expect(summary['customers'], 1);
      expect(summary['repair_jobs'], 1);
      expect(summary['favorites'], 1);

      final accountExistingFav =
          await workshop.toggleFavorite('acct-1', 'guide', 'bootloop');
      expect(accountExistingFav, isTrue);

      final moved = await workshop.claimGuestData('acct-1');
      expect(moved, greaterThan(0));
      expect(await workshop.guestDataSummary(), isEmpty);
      expect(
          (await workshop.customers('acct-1')).single.name, 'Guest Customer');
      expect((await workshop.jobs('acct-1')).single.customerId, 'gc1');
      expect(await workshop.favorites('acct-1'), hasLength(1));
      expect(
          (await db.pendingQueue())
              .where((q) => q['op'] == 'upsert' && q['row_id'] == 'gc1'),
          hasLength(1));
      expect(
          await db.pendingQueue().then(
              (q) => q.where((e) => e['table_name'] == 'diagnostic_sessions')),
          isEmpty);
    });
  });
}
