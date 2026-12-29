import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

import '../models/common.dart';

/// Bundled seed asset path.
const String kSeedAsset = 'assets/seed/catalog.json';

/// Current local schema version.
const int kDbVersion = 1;

/// Opens (and on first run seeds) the on-device SQLite database.
///
/// The database is the single source of truth for the UI. Every write goes to SQLite
/// first, so the app is fully functional offline; the sync engine later pushes the
/// queued rows to Supabase when the technician is signed in and online.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;

  Database get raw => _db;

  static Future<AppDatabase> open({
    sqflite.DatabaseFactory? factory,
    String? path,
    AssetBundle? bundle,
    bool seed = true,
    bool seedOnlyIfEmpty = false,
  }) async {
    final f = factory ?? sqflite.databaseFactory;
    final dbPath =
        path ?? p.join(await f.getDatabasesPath(), 'phone_master_pro.db');
    final db = await f.openDatabase(
      dbPath,
      options: sqflite.OpenDatabaseOptions(
        version: kDbVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          // Version 1 is the first public schema. Future migrations are additive.
        },
      ),
    );
    final instance = AppDatabase._(db);
    if (seed) {
      await instance._seedIfNeeded(bundle ?? rootBundle,
          onlyIfEmpty: seedOnlyIfEmpty);
    }
    return instance;
  }

  Future<void> close() => _db.close();

  // --------------------------------------------------------------------------- schema

  static Future<void> _createSchema(Database db) async {
    const statements = <String>[
      'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT)',
      // ---- shared catalog
      'CREATE TABLE brands (id TEXT PRIMARY KEY, name TEXT NOT NULL, country TEXT, website TEXT, updated_at TEXT)',
      'CREATE TABLE processors (id TEXT PRIMARY KEY, vendor_group TEXT, vendor TEXT, family TEXT, marketing_name TEXT, model_number TEXT, architecture TEXT, process_nm TEXT, gpu TEXT, release_year INTEGER, summary TEXT, identification_procedure TEXT, usb_modes TEXT, diagnostic_procedure TEXT, recovery_procedure TEXT, known_errors TEXT, compatibility_warnings TEXT, docs_url TEXT, updated_at TEXT)',
      'CREATE TABLE devices (id TEXT PRIMARY KEY, brand_id TEXT, brand_name TEXT, model_name TEXT, model_numbers TEXT, codename TEXT, release_year INTEGER, launch_os TEXT, notes TEXT, verified INTEGER, updated_at TEXT)',
      'CREATE TABLE device_processors (device_id TEXT NOT NULL, processor_id TEXT NOT NULL, is_primary INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (device_id, processor_id))',
      'CREATE TABLE firmware (id TEXT PRIMARY KEY, brand_id TEXT, brand_name TEXT, device_id TEXT, model_name TEXT, codename TEXT, region TEXT, android_version TEXT, build_number TEXT, firmware_version TEXT, source_type TEXT, source_name TEXT, source_url TEXT, file_size_bytes INTEGER, checksum TEXT, checksum_algorithm TEXT, compatibility_notes TEXT, release_notes TEXT, published_at TEXT, verification_status TEXT, verified INTEGER, created_by TEXT, created_at TEXT, updated_at TEXT, deleted_at TEXT, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE INDEX firmware_codename_idx ON firmware (codename)',
      'CREATE TABLE firmware_download_sources (id TEXT PRIMARY KEY, brand_name TEXT, title TEXT, url TEXT, source_type TEXT, description TEXT, verified INTEGER, updated_at TEXT)',
      'CREATE TABLE drivers (id TEXT PRIMARY KEY, name TEXT, category TEXT, vendor TEXT, supported_os TEXT, description TEXT, installation_steps TEXT, official_url TEXT, compatibility TEXT, troubleshooting TEXT, android_installable INTEGER, updated_at TEXT)',
      'CREATE TABLE servicing_tools (id TEXT PRIMARY KEY, name TEXT, vendor TEXT, category TEXT, description TEXT, official_url TEXT, license TEXT, platforms TEXT, authorized_channels_only INTEGER, notes TEXT, updated_at TEXT)',
      'CREATE TABLE tool_compatibility (id TEXT PRIMARY KEY, tool_id TEXT, processor_id TEXT, notes TEXT, UNIQUE (tool_id, processor_id))',
      'CREATE TABLE diagnostic_categories (id TEXT PRIMARY KEY, slug TEXT, name TEXT, description TEXT, icon TEXT, sort_order INTEGER, updated_at TEXT)',
      'CREATE TABLE diagnostic_procedures (id TEXT PRIMARY KEY, category_id TEXT, slug TEXT, title TEXT, summary TEXT, difficulty TEXT, possible_causes TEXT, initial_checks TEXT, diagnostic_steps TEXT, software_steps TEXT, hardware_steps TEXT, required_tools TEXT, risks TEXT, next_steps TEXT, red_flags TEXT, decision_tree TEXT, updated_at TEXT)',
      'CREATE TABLE repair_guides (id TEXT PRIMARY KEY, slug TEXT, title TEXT, category TEXT, brand_name TEXT, model_name TEXT, processor TEXT, symptoms TEXT, tools_required TEXT, warnings TEXT, difficulty TEXT, overview TEXT, related_slugs TEXT, tags TEXT, updated_at TEXT)',
      'CREATE TABLE repair_guide_steps (id TEXT PRIMARY KEY, guide_id TEXT, step_order INTEGER, title TEXT, body TEXT, warning TEXT, updated_at TEXT)',
      'CREATE TABLE fault_codes (id TEXT PRIMARY KEY, code TEXT, brand_name TEXT, category TEXT, description TEXT, causes TEXT, resolution TEXT, severity TEXT, updated_at TEXT)',
      'CREATE TABLE announcements (id TEXT PRIMARY KEY, title TEXT, body TEXT, severity TEXT, active INTEGER, published_at TEXT, expires_at TEXT, updated_at TEXT)',
      'CREATE TABLE application_settings (key TEXT PRIMARY KEY, value TEXT, description TEXT, is_public INTEGER, updated_at TEXT)',
      'CREATE TABLE unlocking_workflows (id TEXT PRIMARY KEY, category TEXT, title TEXT, summary TEXT, eligibility TEXT, requirements TEXT, steps TEXT, warnings TEXT, official_url TEXT, official_label TEXT)',
      // ---- per-technician workshop data (synced)
      'CREATE TABLE customers (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE INDEX customers_user_idx ON customers (user_id, updated_at)',
      'CREATE TABLE repair_jobs (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, customer_id TEXT, device_label TEXT NOT NULL, brand TEXT, model TEXT, imei_tail TEXT, reported_issue TEXT, diagnosis TEXT, status TEXT NOT NULL DEFAULT \'intake\', priority TEXT NOT NULL DEFAULT \'normal\', technician_notes TEXT, estimated_cost REAL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE INDEX repair_jobs_user_idx ON repair_jobs (user_id, updated_at)',
      'CREATE TABLE repair_history (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, job_id TEXT, action TEXT NOT NULL, details TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE INDEX repair_history_job_idx ON repair_history (job_id, created_at)',
      'CREATE TABLE device_connections (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, job_id TEXT, device_label TEXT NOT NULL, vendor TEXT, product TEXT, manufacturer TEXT, model TEXT, codename TEXT, android_version TEXT, build_number TEXT, processor TEXT, connection_types TEXT, properties TEXT, raw_usb TEXT, connected_at TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE downloads (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, kind TEXT NOT NULL, entity_id TEXT, title TEXT NOT NULL, source_url TEXT, status TEXT NOT NULL DEFAULT \'queued\', bytes_received INTEGER NOT NULL DEFAULT 0, total_bytes INTEGER, checksum TEXT, checksum_algorithm TEXT, checksum_verified INTEGER, error TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, dirty INTEGER NOT NULL DEFAULT 0)',
      'CREATE TABLE favorites (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, entity_type TEXT NOT NULL, entity_id TEXT NOT NULL, created_at TEXT NOT NULL, dirty INTEGER NOT NULL DEFAULT 0, UNIQUE (user_id, entity_type, entity_id))',
      'CREATE TABLE audit_logs (id TEXT PRIMARY KEY, user_id TEXT NOT NULL, action TEXT NOT NULL, entity_type TEXT, entity_id TEXT, details TEXT, created_at TEXT NOT NULL, dirty INTEGER NOT NULL DEFAULT 1)',
      // ---- local-only
      'CREATE TABLE diagnostic_sessions (id TEXT PRIMARY KEY, user_id TEXT, procedure_id TEXT, procedure_slug TEXT, procedure_title TEXT, answers TEXT, outcome_node TEXT, outcome_title TEXT, outcome_summary TEXT, requires_flash INTEGER, flash_blocked INTEGER, status TEXT, created_at TEXT, updated_at TEXT, dirty INTEGER NOT NULL DEFAULT 1)',
      'CREATE TABLE sync_queue (id INTEGER PRIMARY KEY AUTOINCREMENT, table_name TEXT NOT NULL, row_id TEXT NOT NULL, op TEXT NOT NULL, created_at TEXT NOT NULL)',
      'CREATE INDEX sync_queue_row_idx ON sync_queue (table_name, row_id)',
    ];
    for (final sql in statements) {
      await db.execute(sql);
    }
  }

  // --------------------------------------------------------------------------- key/value

  Future<String?> getKv(String key) async {
    final rows =
        await _db.query('kv', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setKv(String key, String value) async {
    await _db.insert('kv', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> removeKv(String key) async {
    await _db.delete('kv', where: 'key = ?', whereArgs: [key]);
  }

  Future<Map<String, String>> allKv() async {
    final rows = await _db.query('kv');
    return {
      for (final r in rows) r['key'] as String: (r['value'] as String?) ?? '',
    };
  }

  // --------------------------------------------------------------------------- seeding

  /// Column/value normalisation for catalog rows coming from the JSON asset or Supabase.
  static const Map<String, List<String>> _catalogColumns = {
    'brands': ['id', 'name', 'country', 'website', 'updated_at'],
    'processors': [
      'id',
      'vendor_group',
      'vendor',
      'family',
      'marketing_name',
      'model_number',
      'architecture',
      'process_nm',
      'gpu',
      'release_year',
      'summary',
      'identification_procedure',
      'usb_modes',
      'diagnostic_procedure',
      'recovery_procedure',
      'known_errors',
      'compatibility_warnings',
      'docs_url',
      'updated_at',
    ],
    'devices': [
      'id',
      'brand_id',
      'brand_name',
      'model_name',
      'model_numbers',
      'codename',
      'release_year',
      'launch_os',
      'notes',
      'verified',
      'updated_at'
    ],
    'device_processors': ['device_id', 'processor_id', 'is_primary'],
    'firmware': [
      'id',
      'brand_id',
      'brand_name',
      'device_id',
      'model_name',
      'codename',
      'region',
      'android_version',
      'build_number',
      'firmware_version',
      'source_type',
      'source_name',
      'source_url',
      'file_size_bytes',
      'checksum',
      'checksum_algorithm',
      'compatibility_notes',
      'release_notes',
      'published_at',
      'verification_status',
      'verified',
      'created_by',
      'created_at',
      'updated_at',
      'deleted_at',
    ],
    'firmware_download_sources': [
      'id',
      'brand_name',
      'title',
      'url',
      'source_type',
      'description',
      'verified',
      'updated_at'
    ],
    'drivers': [
      'id',
      'name',
      'category',
      'vendor',
      'supported_os',
      'description',
      'installation_steps',
      'official_url',
      'compatibility',
      'troubleshooting',
      'android_installable',
      'updated_at'
    ],
    'servicing_tools': [
      'id',
      'name',
      'vendor',
      'category',
      'description',
      'official_url',
      'license',
      'platforms',
      'authorized_channels_only',
      'notes',
      'updated_at'
    ],
    'tool_compatibility': ['id', 'tool_id', 'processor_id', 'notes'],
    'diagnostic_categories': [
      'id',
      'slug',
      'name',
      'description',
      'icon',
      'sort_order',
      'updated_at'
    ],
    'diagnostic_procedures': [
      'id',
      'category_id',
      'slug',
      'title',
      'summary',
      'difficulty',
      'possible_causes',
      'initial_checks',
      'diagnostic_steps',
      'software_steps',
      'hardware_steps',
      'required_tools',
      'risks',
      'next_steps',
      'red_flags',
      'decision_tree',
      'updated_at',
    ],
    'repair_guides': [
      'id',
      'slug',
      'title',
      'category',
      'brand_name',
      'model_name',
      'processor',
      'symptoms',
      'tools_required',
      'warnings',
      'difficulty',
      'overview',
      'related_slugs',
      'tags',
      'updated_at'
    ],
    'repair_guide_steps': [
      'id',
      'guide_id',
      'step_order',
      'title',
      'body',
      'warning',
      'updated_at'
    ],
    'fault_codes': [
      'id',
      'code',
      'brand_name',
      'category',
      'description',
      'causes',
      'resolution',
      'severity',
      'updated_at'
    ],
    'announcements': [
      'id',
      'title',
      'body',
      'severity',
      'active',
      'published_at',
      'expires_at',
      'updated_at'
    ],
    'application_settings': [
      'key',
      'value',
      'description',
      'is_public',
      'updated_at'
    ],
  };

  static const Map<String, List<String>> _jsonColumns = {
    'processors': ['usb_modes', 'known_errors'],
    'devices': ['model_numbers'],
    'drivers': ['supported_os', 'installation_steps', 'troubleshooting'],
    'servicing_tools': ['platforms'],
    'diagnostic_procedures': [
      'possible_causes',
      'initial_checks',
      'diagnostic_steps',
      'software_steps',
      'hardware_steps',
      'required_tools',
      'risks',
      'next_steps',
      'red_flags',
      'decision_tree',
    ],
    'repair_guides': [
      'symptoms',
      'tools_required',
      'warnings',
      'related_slugs',
      'tags'
    ],
    'fault_codes': ['causes'],
    'application_settings': ['value'],
  };

  static const Map<String, List<String>> _boolColumns = {
    'devices': ['verified'],
    'device_processors': ['is_primary'],
    'firmware': ['verified'],
    'firmware_download_sources': ['verified'],
    'drivers': ['android_installable'],
    'servicing_tools': ['authorized_channels_only'],
    'announcements': ['active'],
    'application_settings': ['is_public'],
  };

  /// Primary conflict column(s) per catalog table.
  static const Map<String, List<String>> catalogKeys = {
    'brands': ['id'],
    'processors': ['id'],
    'devices': ['id'],
    'device_processors': ['device_id', 'processor_id'],
    'firmware': ['id'],
    'firmware_download_sources': ['id'],
    'drivers': ['id'],
    'servicing_tools': ['id'],
    'tool_compatibility': ['id'],
    'diagnostic_categories': ['id'],
    'diagnostic_procedures': ['id'],
    'repair_guides': ['id'],
    'repair_guide_steps': ['id'],
    'fault_codes': ['id'],
    'announcements': ['id'],
    'application_settings': ['key'],
  };

  /// Tables the app pulls from / pushes to Supabase (shared catalog).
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

  /// Converts a catalog row (JSON asset or Supabase response) into SQLite-safe values.
  static Map<String, dynamic> normalizeCatalogRow(
      String table, Map<String, dynamic> row,
      {String? fallbackUpdatedAt}) {
    final columns = _catalogColumns[table];
    if (columns == null) throw ArgumentError('Unknown catalog table $table');
    final jsonCols = _jsonColumns[table] ?? const <String>[];
    final boolCols = _boolColumns[table] ?? const <String>[];
    final out = <String, dynamic>{};
    for (final col in columns) {
      var v = row[col];
      if (jsonCols.contains(col)) {
        if (v is String) {
          v = v.isEmpty ? null : v;
        } else if (v != null) {
          v = jsonEncode(v);
        }
      } else if (boolCols.contains(col)) {
        if (v != null) v = asBool(v) ? 1 : 0;
      } else if (v is Map || v is List) {
        v = jsonEncode(v);
      } else if (v is num && (col.endsWith('_id') || col == 'release_year')) {
        // Never expected: ids are UUIDs. Keep numbers as text for TEXT columns.
        v = v.toString();
      }
      out[col] = v;
    }
    if (table == 'repair_guide_steps' && out['updated_at'] == null) {
      out['updated_at'] = fallbackUpdatedAt ?? nowIso();
    }
    if (table == 'announcements' && out['updated_at'] == null) {
      out['updated_at'] = out['published_at'] ?? fallbackUpdatedAt ?? nowIso();
    }
    return out;
  }

  Future<void> _seedIfNeeded(AssetBundle bundle,
      {bool onlyIfEmpty = false}) async {
    final raw = await bundle.loadString(kSeedAsset);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final version = asString(data['catalog_version'], '1');
    final current = await getKv('seed_version');
    final existing = Sqflite.firstIntValue(
            await _db.rawQuery('SELECT COUNT(*) FROM processors')) ??
        0;
    if (onlyIfEmpty && existing > 0) return;
    if (current == version && existing > 0) return;
    await seedFromJson(data);
  }

  /// Inserts the bundled catalog. Shared rows already present are left untouched except that
  /// remote rows that are newer than non-dirty local rows are refreshed.
  Future<void> seedFromJson(Map<String, dynamic> data) async {
    final generatedAt = asStringOrNull(data['generated_at']) ?? nowIso();
    await _db.transaction((txn) async {
      for (final table in catalogTables) {
        final rows = data[table];
        if (rows is! List) continue;
        for (final r in rows) {
          if (r is! Map) continue;
          final row = normalizeCatalogRow(table, Map<String, dynamic>.from(r),
              fallbackUpdatedAt: generatedAt);
          await _insertCatalogRow(txn, table, row,
              overwriteExisting: table != 'firmware');
        }
      }
      final workflows = data['unlocking_workflows'];
      if (workflows is List) {
        for (final w in workflows) {
          if (w is! Map) continue;
          final m = Map<String, dynamic>.from(w);
          final norm = <String, dynamic>{
            'id': asString(m['id']),
            'category': asString(m['category']),
            'title': asString(m['title']),
            'summary': asString(m['summary']),
            'eligibility': jsonEncode(m['eligibility'] ?? const []),
            'requirements': jsonEncode(m['requirements'] ?? const []),
            'steps': jsonEncode(m['steps'] ?? const []),
            'warnings': jsonEncode(m['warnings'] ?? const []),
            'official_url': m['official_url'],
            'official_label': m['official_label'],
          };
          await txn.insert('unlocking_workflows', norm,
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      await txn.insert(
          'kv',
          {
            'key': 'seed_version',
            'value': asString(data['catalog_version'], '1')
          },
          conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.insert(
          'kv', {'key': 'catalog_generated_at', 'value': generatedAt},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Inserts or refreshes a catalog row inside an existing transaction.
  /// For `firmware`, local dirty edits win over remote/seed versions.
  static Future<void> _insertCatalogRow(
    DatabaseExecutor txn,
    String table,
    Map<String, dynamic> row, {
    required bool overwriteExisting,
    bool fromRemote = false,
  }) async {
    if (table == 'firmware') {
      final id = row['id'] as String?;
      final existing = await txn.query('firmware',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (existing.isNotEmpty) {
        final local = existing.first;
        final isDirty = asBool(local['dirty']);
        final remoteNewer = isNewer(
            row['updated_at']?.toString(), local['updated_at']?.toString());
        // Local wins unless the incoming version is strictly newer (last write wins).
        if (!remoteNewer) return;
        // A seed run never overwrites a local admin edit.
        if (!fromRemote && isDirty) return;
        final merged = Map<String, dynamic>.from(row)..['dirty'] = 0;
        await txn.update('firmware', merged, where: 'id = ?', whereArgs: [id]);
        return;
      }
      await txn.insert('firmware', {...row, 'dirty': 0});
      return;
    }
    if (table == 'device_processors') {
      await txn.insert(table, row,
          conflictAlgorithm: ConflictAlgorithm.replace);
      return;
    }
    if (!overwriteExisting) {
      await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.ignore);
      return;
    }
    // Shared catalog rows: only replace when missing or the incoming row is newer
    // (or has no updated_at column).
    final keys = _catalogColumns[table]!;
    final String pk;
    if (keys.contains('id')) {
      pk = 'id';
    } else if (keys.contains('key')) {
      pk = 'key';
    } else {
      pk = keys.first;
    }
    final existing = await txn.query(table,
        where: '$pk = ?', whereArgs: [row[pk]], limit: 1);
    if (existing.isEmpty) {
      await txn.insert(table, row,
          conflictAlgorithm: ConflictAlgorithm.replace);
      return;
    }
    final hasUpdatedAt = keys.contains('updated_at');
    if (!hasUpdatedAt ||
        isNewer(row['updated_at']?.toString(),
            existing.first['updated_at']?.toString())) {
      await txn.insert(table, row,
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// Applies rows pulled from Supabase to the local catalog.
  Future<int> applyRemoteCatalogRows(
      String table, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return 0;
    var applied = 0;
    final generatedAt = nowIso();
    await _db.transaction((txn) async {
      for (final r in rows) {
        final row =
            normalizeCatalogRow(table, r, fallbackUpdatedAt: generatedAt);
        await _insertCatalogRow(txn, table, row,
            overwriteExisting: true, fromRemote: true);
        applied++;
      }
    });
    return applied;
  }

  // --------------------------------------------------------------------------- sync queue

  /// Adds a pending change to the sync queue. Repeated edits to the same row coalesce
  /// into a single entry (latest operation wins).
  Future<void> enqueue(
      DatabaseExecutor? txn, String table, String rowId, String op) async {
    final ex = txn ?? _db;
    await ex.delete('sync_queue',
        where: 'table_name = ? AND row_id = ?', whereArgs: [table, rowId]);
    await ex.insert('sync_queue', {
      'table_name': table,
      'row_id': rowId,
      'op': op,
      'created_at': nowIso(),
    });
  }

  Future<List<Map<String, dynamic>>> pendingQueue() =>
      _db.query('sync_queue', orderBy: 'id ASC');

  Future<int> pendingCount() async =>
      Sqflite.firstIntValue(
          await _db.rawQuery('SELECT COUNT(*) FROM sync_queue')) ??
      0;

  Future<void> removeQueueEntries(Iterable<int> ids) async {
    if (ids.isEmpty) return;
    await _db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<int> clearQueueFor(String table) async =>
      _db.delete('sync_queue', where: 'table_name = ?', whereArgs: [table]);
}

/// Convenience alias so files can refer to the sqflite types without another import.
typedef Database = sqflite.Database;
typedef DatabaseExecutor = sqflite.DatabaseExecutor;
typedef ConflictAlgorithm = sqflite.ConflictAlgorithm;

/// Small helper around `sqflite.firstIntValue`.
class Sqflite {
  static int? firstIntValue(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return null;
    final first = rows.first.values.first;
    if (first is int) return first;
    return int.tryParse(first?.toString() ?? '');
  }
}
