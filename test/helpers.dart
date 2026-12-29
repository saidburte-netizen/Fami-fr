import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Reads assets straight from the package folder so database tests do not need a widget binding.
class FileAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    // Synchronous read keeps the future resolvable inside `testWidgets`' fake-async zone.
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}

/// Factory that runs SQLite in the current isolate. Works both in plain tests and
/// inside `testWidgets` (whose fake-async zone never resumes isolate responses).
DatabaseFactory get testDatabaseFactory {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate;
}

/// Opens an in-memory SQLite database seeded from `assets/seed/catalog.json`.
Future<AppDatabase> openTestDb({bool seed = true}) async {
  return AppDatabase.open(
    factory: testDatabaseFactory,
    path: inMemoryDatabasePath,
    bundle: FileAssetBundle(),
    seed: seed,
  );
}

Map<String, dynamic> loadSeedJson() =>
    jsonDecode(File('assets/seed/catalog.json').readAsStringSync())
        as Map<String, dynamic>;

/// Loads the bundled seed JSON into a fresh, unseeded database (for restore-style tests).
Future<AppDatabase> openEmptyTestDb() => openTestDb(seed: false);
