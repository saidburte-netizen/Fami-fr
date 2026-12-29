import '../models/catalog_models.dart';
import '../models/common.dart';
import 'app_database.dart';

class CatalogCounts {
  const CatalogCounts({
    required this.brands,
    required this.processors,
    required this.devices,
    required this.firmware,
    required this.guides,
    required this.procedures,
    required this.drivers,
    required this.tools,
    required this.faultCodes,
    required this.unlocking,
  });

  final int brands;
  final int processors;
  final int devices;
  final int firmware;
  final int guides;
  final int procedures;
  final int drivers;
  final int tools;
  final int faultCodes;
  final int unlocking;
}

class SearchHit {
  const SearchHit(
      {required this.type,
      required this.id,
      required this.title,
      required this.subtitle});
  final String
      type; // processor | device | firmware | guide | diagnostic | fault
  final String id;
  final String title;
  final String subtitle;
}

/// Read access to the bundled/shared catalog plus admin editing of firmware records.
class CatalogRepository {
  CatalogRepository(this._db);

  final AppDatabase _db;

  Database get _d => _db.raw;

  // --------------------------------------------------------------------------- brands / processors / devices

  Future<List<Brand>> brands() async {
    final rows = await _d.query('brands', orderBy: 'name COLLATE NOCASE');
    return rows.map(Brand.fromMap).toList();
  }

  Future<List<Processor>> processors(
      {String? vendorGroup, String? query}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (vendorGroup != null && vendorGroup.isNotEmpty) {
      where.add('vendor_group = ?');
      args.add(vendorGroup);
    }
    final rows = await _d.query(
      'processors',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'vendor_group, marketing_name COLLATE NOCASE',
    );
    final list = rows.map(Processor.fromMap).toList();
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return list;
    return list
        .where((p) =>
            p.marketingName.toLowerCase().contains(q) ||
            (p.modelNumber ?? '').toLowerCase().contains(q) ||
            (p.vendorGroup).toLowerCase().contains(q) ||
            (p.vendor ?? '').toLowerCase().contains(q) ||
            (p.family ?? '').toLowerCase().contains(q))
        .toList();
  }

  Future<List<String>> processorVendorGroups() async {
    final rows = await _d.rawQuery(
      'SELECT vendor_group, COUNT(*) AS c FROM processors GROUP BY vendor_group ORDER BY c DESC, vendor_group ASC',
    );
    return rows.map((r) => r['vendor_group'] as String).toList();
  }

  Future<Processor?> processorById(String id) async {
    final rows = await _d.query('processors',
        where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Processor.fromMap(rows.first);
  }

  Future<List<Device>> devices() async {
    final rows = await _d.query('devices',
        orderBy: 'brand_name COLLATE NOCASE, model_name COLLATE NOCASE');
    return rows.map(Device.fromMap).toList();
  }

  Future<Device?> deviceById(String id) async {
    final rows =
        await _d.query('devices', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Device.fromMap(rows.first);
  }

  Future<List<DeviceProcessor>> deviceProcessors() async {
    final rows = await _d.query('device_processors');
    return rows.map(DeviceProcessor.fromMap).toList();
  }

  /// All devices that use [processorId] (primary link first).
  Future<List<Device>> devicesForProcessor(String processorId) async {
    final rows = await _d.rawQuery(
      'SELECT d.* FROM devices d JOIN device_processors dp ON dp.device_id = d.id '
      'WHERE dp.processor_id = ? ORDER BY dp.is_primary DESC, d.model_name COLLATE NOCASE',
      [processorId],
    );
    return rows.map(Device.fromMap).toList();
  }

  /// Processors used by a device, with the primary one first.
  Future<List<Processor>> processorsForDevice(String deviceId) async {
    final rows = await _d.rawQuery(
      'SELECT p.* FROM processors p JOIN device_processors dp ON dp.processor_id = p.id '
      'WHERE dp.device_id = ? ORDER BY dp.is_primary DESC, p.marketing_name COLLATE NOCASE',
      [deviceId],
    );
    return rows.map(Processor.fromMap).toList();
  }

  // --------------------------------------------------------------------------- firmware

  Future<List<Firmware>> firmwareList(
      {bool includeDeleted = false, String? brandName}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (!includeDeleted) where.add('deleted_at IS NULL');
    if (brandName != null && brandName.isNotEmpty) {
      where.add('brand_name = ?');
      args.add(brandName);
    }
    final rows = await _d.query(
      'firmware',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy:
          'brand_name COLLATE NOCASE, model_name COLLATE NOCASE, codename COLLATE NOCASE',
    );
    return rows.map(Firmware.fromMap).toList();
  }

  Future<Firmware?> firmwareById(String id) async {
    final rows =
        await _d.query('firmware', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Firmware.fromMap(rows.first);
  }

  Future<List<FirmwareSource>> firmwareSources() async {
    final rows = await _d.query('firmware_download_sources',
        orderBy: 'brand_name, title');
    return rows.map(FirmwareSource.fromMap).toList();
  }

  /// Saves an admin firmware edit locally and queues it for push when [queue] is true.
  Future<void> saveFirmware(Firmware firmware, {bool queue = true}) async {
    final row = firmware.copyWith(dirty: queue || firmware.dirty).toDbMap();
    await _d.insert('firmware', row,
        conflictAlgorithm: ConflictAlgorithm.replace);
    if (queue) await _db.enqueue(null, 'firmware', firmware.id, 'upsert');
  }

  Future<void> softDeleteFirmware(String id) async {
    final now = nowIso();
    await _d.update(
      'firmware',
      {'deleted_at': now, 'updated_at': now, 'dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _db.enqueue(null, 'firmware', id, 'upsert');
  }

  Future<void> restoreFirmware(String id) async {
    final now = nowIso();
    await _d.update(
      'firmware',
      {'deleted_at': null, 'updated_at': now, 'dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _db.enqueue(null, 'firmware', id, 'upsert');
  }

  // --------------------------------------------------------------------------- drivers / tools

  Future<List<Driver>> drivers() async {
    final rows =
        await _d.query('drivers', orderBy: 'category, name COLLATE NOCASE');
    return rows.map(Driver.fromMap).toList();
  }

  Future<Driver?> driverById(String id) async {
    final rows =
        await _d.query('drivers', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Driver.fromMap(rows.first);
  }

  Future<List<ServicingTool>> tools() async {
    final rows =
        await _d.query('servicing_tools', orderBy: 'name COLLATE NOCASE');
    return rows.map(ServicingTool.fromMap).toList();
  }

  Future<List<ToolCompatibility>> toolCompatibility() async {
    final rows = await _d.query('tool_compatibility');
    return rows.map(ToolCompatibility.fromMap).toList();
  }

  // --------------------------------------------------------------------------- diagnostics

  Future<List<DiagnosticCategory>> diagnosticCategories() async {
    final rows = await _d.query('diagnostic_categories',
        orderBy: 'sort_order ASC, name COLLATE NOCASE');
    return rows.map(DiagnosticCategory.fromMap).toList();
  }

  Future<List<DiagnosticProcedure>> diagnosticProcedures() async {
    final rows = await _d.query('diagnostic_procedures',
        orderBy: 'title COLLATE NOCASE');
    return rows.map(DiagnosticProcedure.fromMap).toList();
  }

  Future<DiagnosticProcedure?> procedureBySlug(String slug) async {
    final rows = await _d.query('diagnostic_procedures',
        where: 'slug = ?', whereArgs: [slug], limit: 1);
    return rows.isEmpty ? null : DiagnosticProcedure.fromMap(rows.first);
  }

  // --------------------------------------------------------------------------- guides

  Future<List<RepairGuide>> guides({String? category, String? query}) async {
    final rows =
        await _d.query('repair_guides', orderBy: 'title COLLATE NOCASE');
    var list = rows.map(RepairGuide.fromMap).toList();
    if (category != null && category.isNotEmpty) {
      list = list.where((g) => g.category == category).toList();
    }
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      list = list.where((g) => _guideMatches(g, q)).toList();
    }
    return list;
  }

  bool _guideMatches(RepairGuide g, String q) {
    return g.title.toLowerCase().contains(q) ||
        (g.overview ?? '').toLowerCase().contains(q) ||
        g.category.toLowerCase().contains(q) ||
        g.brandName.toLowerCase().contains(q) ||
        g.modelName.toLowerCase().contains(q) ||
        g.processor.toLowerCase().contains(q) ||
        g.tags.any((t) => t.toLowerCase().contains(q)) ||
        g.symptoms.any((s) => s.toLowerCase().contains(q));
  }

  Future<List<String>> guideCategories() async {
    final rows = await _d.rawQuery(
        'SELECT DISTINCT category FROM repair_guides ORDER BY category');
    return rows.map((r) => r['category'] as String).toList();
  }

  Future<RepairGuide?> guideBySlug(String slug) async {
    final rows = await _d.query('repair_guides',
        where: 'slug = ?', whereArgs: [slug], limit: 1);
    return rows.isEmpty ? null : RepairGuide.fromMap(rows.first);
  }

  Future<List<RepairGuide>> guidesBySlugs(List<String> slugs) async {
    if (slugs.isEmpty) return const [];
    final placeholders = List.filled(slugs.length, '?').join(',');
    final rows = await _d.query('repair_guides',
        where: 'slug IN ($placeholders)', whereArgs: slugs);
    final list = rows.map(RepairGuide.fromMap).toList();
    list.sort((a, b) => slugs.indexOf(a.slug).compareTo(slugs.indexOf(b.slug)));
    return list;
  }

  Future<List<GuideStep>> stepsForGuide(String guideId) async {
    final rows = await _d.query('repair_guide_steps',
        where: 'guide_id = ?', whereArgs: [guideId], orderBy: 'step_order ASC');
    return rows.map(GuideStep.fromMap).toList();
  }

  Future<List<FaultCode>> faultCodes() async {
    final rows = await _d.query('fault_codes', orderBy: 'brand_name, code');
    return rows.map(FaultCode.fromMap).toList();
  }

  Future<List<Announcement>> activeAnnouncements() async {
    final rows = await _d.query('announcements', orderBy: 'published_at DESC');
    final now = DateTime.now().toUtc();
    return rows
        .map(Announcement.fromMap)
        .where((a) => a.isVisibleAt(now))
        .toList();
  }

  Future<List<AppSetting>> settings() async {
    final rows = await _d.query('application_settings', orderBy: 'key');
    return rows.map(AppSetting.fromMap).toList();
  }

  Future<List<UnlockingWorkflow>> unlockingWorkflows() async {
    final rows =
        await _d.query('unlocking_workflows', orderBy: 'category, title');
    return rows.map((r) {
      return UnlockingWorkflow.fromMap({
        ...r,
        'eligibility': decodeJson(r['eligibility'], const <String>[]),
        'requirements': decodeJson(r['requirements'], const <String>[]),
        'steps': decodeJson(r['steps'], const <Map<String, dynamic>>[]),
        'warnings': decodeJson(r['warnings'], const <String>[]),
      });
    }).toList();
  }

  // --------------------------------------------------------------------------- counts / search

  Future<CatalogCounts> counts() async {
    Future<int> count(String table, {String? where}) async {
      final rows = await _d.rawQuery(
          'SELECT COUNT(*) AS c FROM $table${where == null ? '' : ' WHERE $where'}');
      return asInt(rows.first['c']);
    }

    return CatalogCounts(
      brands: await count('brands'),
      processors: await count('processors'),
      devices: await count('devices'),
      firmware: await count('firmware', where: 'deleted_at IS NULL'),
      guides: await count('repair_guides'),
      procedures: await count('diagnostic_procedures'),
      drivers: await count('drivers'),
      tools: await count('servicing_tools'),
      faultCodes: await count('fault_codes'),
      unlocking: await count('unlocking_workflows'),
    );
  }

  /// Offline full-text-ish search across the most useful catalog entities.
  Future<List<SearchHit>> search(String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) return const [];
    final hits = <SearchHit>[];

    for (final p in await processors()) {
      if (p.marketingName.toLowerCase().contains(q) ||
          (p.modelNumber ?? '').toLowerCase().contains(q) ||
          (p.family ?? '').toLowerCase().contains(q)) {
        hits.add(SearchHit(
          type: 'processor',
          id: p.id,
          title: p.marketingName,
          subtitle: [p.vendorGroup, if (p.modelNumber != null) p.modelNumber!]
              .join(' - '),
        ));
      }
    }
    for (final d in await devices()) {
      if (d.modelName.toLowerCase().contains(q) ||
          (d.codename ?? '').toLowerCase().contains(q) ||
          d.modelNumbers.any((n) => n.toLowerCase().contains(q))) {
        hits.add(SearchHit(
          type: 'device',
          id: d.id,
          title: '${d.brandName ?? ''} ${d.modelName}'.trim(),
          subtitle: [
            if (d.codename != null) d.codename!,
            if (d.modelNumbers.isNotEmpty) d.modelNumbers.first
          ].join(' - '),
        ));
      }
    }
    for (final f in await firmwareList()) {
      if (f.modelName.toLowerCase().contains(q) ||
          f.codename.toLowerCase().contains(q) ||
          f.brandName.toLowerCase().contains(q)) {
        hits.add(SearchHit(
          type: 'firmware',
          id: f.id,
          title: '${f.brandName} ${f.modelName}',
          subtitle:
              '${f.codename} - ${f.firmwareVersion ?? f.sourceName ?? 'firmware record'}',
        ));
      }
    }
    for (final g in await guides()) {
      if (_guideMatches(g, q)) {
        hits.add(SearchHit(
          type: 'guide',
          id: g.slug,
          title: g.title,
          subtitle: 'Guide - ${g.brandName}',
        ));
      }
    }
    for (final p in await diagnosticProcedures()) {
      if (p.title.toLowerCase().contains(q) ||
          (p.summary ?? '').toLowerCase().contains(q)) {
        hits.add(SearchHit(
            type: 'diagnostic',
            id: p.slug,
            title: p.title,
            subtitle: 'Recovery assistant'));
      }
    }
    for (final f in await faultCodes()) {
      if (f.code.toLowerCase().contains(q) ||
          (f.description ?? '').toLowerCase().contains(q)) {
        hits.add(SearchHit(
            type: 'fault',
            id: f.id,
            title: f.code,
            subtitle: f.description ?? f.brandName));
      }
    }
    return hits.take(40).toList();
  }
}
