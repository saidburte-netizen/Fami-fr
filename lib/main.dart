import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'data/local/app_database.dart';
import 'state/core_providers.dart';

/// Compile-time defaults, e.g. `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
/// The anon key is a publishable client key; never pass a service_role key.
const String _envUrl = String.fromEnvironment('SUPABASE_URL');
const String _envAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppDatabase? database;
  String? databaseError;
  try {
    database = await AppDatabase.open(seedOnlyIfEmpty: false);
  } catch (e) {
    databaseError = e.toString();
  }

  AppConfig config = const AppConfig();
  String? configError;
  try {
    final stored = await ConfigStore().read();
    if (stored.isComplete) {
      config = stored;
    } else if (_envUrl.trim().isNotEmpty && _envAnonKey.trim().isNotEmpty) {
      config = AppConfig(
          supabaseUrl: _envUrl.trim(), supabaseAnonKey: _envAnonKey.trim());
    }
  } catch (e) {
    configError = e.toString();
    if (_envUrl.trim().isNotEmpty && _envAnonKey.trim().isNotEmpty) {
      config = AppConfig(
          supabaseUrl: _envUrl.trim(), supabaseAnonKey: _envAnonKey.trim());
    }
  }

  String? supabaseError;
  if (config.isComplete) {
    try {
      await SupabaseRuntime.ensureInitialized(
          config.supabaseUrl!, config.supabaseAnonKey!);
    } catch (e) {
      supabaseError = 'Online services could not start: $e';
    }
  }

  final boot = Bootstrap(
    database: database,
    config: config,
    databaseError: databaseError,
    configError: configError,
    supabaseError: supabaseError,
    envUrl: _envUrl.trim().isEmpty ? null : _envUrl.trim(),
    envAnonKey: _envAnonKey.trim().isEmpty ? null : _envAnonKey.trim(),
  );

  runApp(
    ProviderScope(
      overrides: [bootstrapProvider.overrideWithValue(boot)],
      child: const PhoneMasterProApp(),
    ),
  );
}
