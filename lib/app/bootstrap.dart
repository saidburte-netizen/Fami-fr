import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/local/app_database.dart';

/// Supabase connection details entered by the technician (or provided via --dart-define).
class AppConfig {
  const AppConfig({this.supabaseUrl, this.supabaseAnonKey});

  final String? supabaseUrl;
  final String? supabaseAnonKey;

  bool get isComplete =>
      (supabaseUrl?.trim().isNotEmpty ?? false) &&
      (supabaseAnonKey?.trim().isNotEmpty ?? false);

  AppConfig copyWith({String? supabaseUrl, String? supabaseAnonKey}) =>
      AppConfig(
        supabaseUrl: supabaseUrl ?? this.supabaseUrl,
        supabaseAnonKey: supabaseAnonKey ?? this.supabaseAnonKey,
      );
}

/// Persists the Supabase URL and anon key in the platform secure store (Android Keystore backed).
class ConfigStore {
  ConfigStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String urlKey = 'pmp_supabase_url';
  static const String anonKeyKey = 'pmp_supabase_anon_key';

  Future<AppConfig> read() async {
    try {
      final url = await _storage.read(key: urlKey);
      final key = await _storage.read(key: anonKeyKey);
      return AppConfig(supabaseUrl: url, supabaseAnonKey: key);
    } catch (_) {
      return const AppConfig();
    }
  }

  Future<void> write(AppConfig config) async {
    try {
      final url = config.supabaseUrl?.trim() ?? '';
      final key = config.supabaseAnonKey?.trim() ?? '';
      if (url.isEmpty || key.isEmpty) {
        await _storage.delete(key: urlKey);
        await _storage.delete(key: anonKeyKey);
      } else {
        await _storage.write(key: urlKey, value: url);
        await _storage.write(key: anonKeyKey, value: key);
      }
    } catch (_) {
      // Secure storage unavailable: the config still lives in memory for this session.
    }
  }

  Future<void> clear() => write(const AppConfig());
}

/// Owns the singleton Supabase SDK instance and supports runtime re-initialisation
/// when the technician changes projects in Settings.
class SupabaseRuntime {
  SupabaseRuntime._();

  static bool _initialized = false;

  static bool get initialized {
    if (!_initialized) return false;
    try {
      Supabase.instance; // ignore: unnecessary_statements
      return true;
    } catch (_) {
      _initialized = false;
      return false;
    }
  }

  static Future<bool> ensureInitialized(String url, String anonKey) async {
    if (initialized) return true;
    await Supabase.initialize(
      url: url.trim(),
      publishableKey: anonKey.trim(),
      debug: false,
    );
    _initialized = true;
    return true;
  }

  static Future<void> reset() async {
    if (_initialized) {
      try {
        await Supabase.instance.dispose();
      } catch (_) {
        // Ignore disposal issues; the instance is being replaced.
      }
    }
    _initialized = false;
  }
}

/// Everything computed once at startup before the widget tree is built.
class Bootstrap {
  const Bootstrap({
    required this.database,
    this.config = const AppConfig(),
    this.databaseError,
    this.configError,
    this.supabaseError,
    this.envUrl,
    this.envAnonKey,
  });

  final AppDatabase? database;
  final AppConfig config;
  final String? databaseError;
  final String? configError;
  final String? supabaseError;

  /// Compile-time defaults from --dart-define (used when no stored config exists).
  final String? envUrl;
  final String? envAnonKey;

  bool get supabaseReady => SupabaseRuntime.initialized;
}
