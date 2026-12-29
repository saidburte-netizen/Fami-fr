import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/bootstrap.dart';
import '../data/local/app_database.dart';
import 'auth_controller.dart';
import 'core_providers.dart';
import 'sync_controller.dart';

class SettingsState {
  const SettingsState({
    this.initialized = false,
    this.themeMode = ThemeMode.dark,
    this.onboardingSeen = false,
    this.config = const AppConfig(),
    this.supabaseReady = false,
    this.supabaseError,
    this.busy = false,
  });

  final bool initialized;
  final ThemeMode themeMode;
  final bool onboardingSeen;
  final AppConfig config;
  final bool supabaseReady;
  final String? supabaseError;
  final bool busy;

  SettingsState copyWith({
    bool? initialized,
    ThemeMode? themeMode,
    bool? onboardingSeen,
    AppConfig? config,
    bool? supabaseReady,
    String? supabaseError,
    bool clearSupabaseError = false,
    bool? busy,
  }) =>
      SettingsState(
        initialized: initialized ?? this.initialized,
        themeMode: themeMode ?? this.themeMode,
        onboardingSeen: onboardingSeen ?? this.onboardingSeen,
        config: config ?? this.config,
        supabaseReady: supabaseReady ?? this.supabaseReady,
        supabaseError:
            clearSupabaseError ? null : (supabaseError ?? this.supabaseError),
        busy: busy ?? this.busy,
      );
}

class SettingsController extends StateNotifier<SettingsState> {
  SettingsController(this._ref, {ConfigStore? configStore})
      : super(const SettingsState()) {
    _configStore = configStore ?? ConfigStore();
    _load();
  }

  final Ref _ref;
  late final ConfigStore _configStore;

  static const _kTheme = 'theme_mode';
  static const _kOnboarding = 'onboarding_seen';

  AppDatabase get _db => _ref.read(databaseProvider);

  Future<void> _load() async {
    final boot = _ref.read(bootstrapProvider);
    ThemeMode mode = ThemeMode.dark;
    var seen = false;
    try {
      final storedMode = await _db.getKv(_kTheme);
      if (storedMode == 'light') mode = ThemeMode.light;
      if (storedMode == 'system') mode = ThemeMode.system;
      seen = (await _db.getKv(_kOnboarding)) == '1';
    } catch (_) {}
    if (!mounted) return;
    state = state.copyWith(
      initialized: true,
      themeMode: mode,
      onboardingSeen: seen,
      config: boot.config,
      supabaseReady: boot.supabaseReady,
      supabaseError: boot.supabaseError,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.system
            ? 'system'
            : 'dark';
    await _db.setKv(_kTheme, value);
    if (mounted) state = state.copyWith(themeMode: mode);
  }

  Future<void> completeOnboarding() async {
    await _db.setKv(_kOnboarding, '1');
    if (mounted) state = state.copyWith(onboardingSeen: true);
  }

  Future<void> replayOnboarding() async {
    await _db.setKv(_kOnboarding, '0');
    if (mounted) state = state.copyWith(onboardingSeen: false);
  }

  /// Validates connectivity and schema of a Supabase project using a throwaway client.
  Future<String?> testConnection(String url, String anonKey) async {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return 'Enter both the project URL and the anon key.';
    }
    SupabaseClient? client;
    try {
      client = SupabaseClient(trimmedUrl, trimmedKey);
      await client
          .from('brands')
          .select('id')
          .limit(1)
          .timeout(const Duration(seconds: 12));
      return null;
    } on PostgrestException catch (e) {
      if (e.code == '42P01') {
        return 'Connected, but the tables are missing. Run the migrations in supabase/migrations first.';
      }
      if (e.code == '42501' || e.message.toLowerCase().contains('permission')) {
        return 'Connected, but the anon key is not allowed to read the catalog. Check your RLS policies and key.';
      }
      return 'Server responded with an error: ${e.message}';
    } catch (e) {
      final text = e.toString();
      if (text.contains('Failed host lookup') ||
          text.contains('SocketException') ||
          text.contains('TimeoutException')) {
        return 'Could not reach the server. Check the URL and your internet connection.';
      }
      if (text.contains('Invalid API key') || text.contains('No API key')) {
        return 'The anon key was rejected. Copy the anon (publishable) key from Supabase project settings.';
      }
      return 'Connection failed: $text';
    } finally {
      try {
        await client?.dispose();
      } catch (_) {}
    }
  }

  /// Saves the Supabase URL + anon key, re-initialises the SDK at runtime and refreshes providers.
  /// Returns null on success or an error message.
  Future<String?> saveServerConfig(String url, String anonKey) async {
    state = state.copyWith(busy: true, clearSupabaseError: true);
    final auth = _ref.read(authControllerProvider);
    if (auth.mode == AuthMode.online) {
      await _ref.read(authControllerProvider.notifier).signOut();
    }
    final config =
        AppConfig(supabaseUrl: url.trim(), supabaseAnonKey: anonKey.trim());
    await _configStore.write(config);
    String? error;
    var ready = false;
    try {
      await SupabaseRuntime.reset();
      ready = await SupabaseRuntime.ensureInitialized(
          config.supabaseUrl!, config.supabaseAnonKey!);
    } catch (e) {
      error = 'Supabase could not start with these settings: $e';
    }
    _ref.read(supabaseEpochProvider.notifier).state++;
    _ref.read(gatewayRevisionProvider.notifier).state++;
    if (!mounted) return error;
    state = state.copyWith(
      config: config,
      supabaseReady: ready,
      supabaseError: error,
      clearSupabaseError: error == null,
      busy: false,
    );
    return error;
  }

  Future<String?> clearServerConfig() async {
    state = state.copyWith(busy: true, clearSupabaseError: true);
    final auth = _ref.read(authControllerProvider);
    if (auth.mode == AuthMode.online) {
      await _ref.read(authControllerProvider.notifier).signOut();
    }
    await _configStore.clear();
    await SupabaseRuntime.reset();
    _ref.read(supabaseEpochProvider.notifier).state++;
    _ref.read(gatewayRevisionProvider.notifier).state++;
    _ref.read(syncControllerProvider.notifier).refreshPending();
    if (!mounted) return null;
    state = state.copyWith(
        config: const AppConfig(),
        supabaseReady: false,
        busy: false,
        clearSupabaseError: true);
    return null;
  }
}

final settingsControllerProvider =
    StateNotifierProvider<SettingsController, SettingsState>(
        (ref) => SettingsController(ref));
