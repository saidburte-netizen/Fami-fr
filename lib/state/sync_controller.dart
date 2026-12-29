import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/remote/sync_service.dart';
import 'auth_controller.dart';
import 'core_providers.dart';

class SyncLogEntry {
  const SyncLogEntry(
      {required this.time, required this.message, required this.ok});
  final String time;
  final String message;
  final bool ok;

  Map<String, dynamic> toJson() => {'time': time, 'message': message, 'ok': ok};

  factory SyncLogEntry.fromJson(Map<String, dynamic> m) => SyncLogEntry(
        time: m['time']?.toString() ?? '',
        message: m['message']?.toString() ?? '',
        ok: m['ok'] == true,
      );
}

class SyncState {
  const SyncState({
    this.initialized = false,
    this.syncing = false,
    this.online = true,
    this.pendingCount = 0,
    this.lastSyncAt,
    this.lastSummary,
    this.lastError,
    this.log = const [],
  });

  final bool initialized;
  final bool syncing;
  final bool online;
  final int pendingCount;
  final String? lastSyncAt;
  final String? lastSummary;
  final String? lastError;
  final List<SyncLogEntry> log;

  SyncState copyWith({
    bool? initialized,
    bool? syncing,
    bool? online,
    int? pendingCount,
    String? lastSyncAt,
    String? lastSummary,
    String? lastError,
    bool clearError = false,
    bool clearSummary = false,
    List<SyncLogEntry>? log,
  }) =>
      SyncState(
        initialized: initialized ?? this.initialized,
        syncing: syncing ?? this.syncing,
        online: online ?? this.online,
        pendingCount: pendingCount ?? this.pendingCount,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        lastSummary: clearSummary ? null : (lastSummary ?? this.lastSummary),
        lastError: clearError ? null : (lastError ?? this.lastError),
        log: log ?? this.log,
      );
}

class SyncController extends StateNotifier<SyncState> {
  SyncController(this._ref) : super(const SyncState()) {
    _init();
  }

  final Ref _ref;
  StreamSubscription<bool>? _sub;
  Timer? _debounce;
  bool _started = false;

  static const _kLastSync = 'last_sync_at';
  static const _kLog = 'sync_log';
  static const int _maxLog = 25;

  Future<void> _init() async {
    if (_started) return;
    _started = true;
    try {
      final probe = _ref.read(connectivityProbeProvider);
      final online = await probe.isOnline();
      if (mounted) state = state.copyWith(online: online, initialized: true);
      _sub = probe.onChanged.listen(_onConnectivityChanged, onError: (_) {});
    } catch (_) {
      if (mounted) state = state.copyWith(initialized: true);
    }
    await _loadLogAndLastSync();
    await refreshPending();
  }

  Future<void> _loadLogAndLastSync() async {
    try {
      final db = _ref.read(databaseProvider);
      final raw = await db.getKv(_kLog);
      final last = await db.getKv(_kLastSync);
      final entries = <SyncLogEntry>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final e in decoded) {
            if (e is Map) {
              entries.add(SyncLogEntry.fromJson(Map<String, dynamic>.from(e)));
            }
          }
        }
      }
      if (mounted) state = state.copyWith(log: entries, lastSyncAt: last);
    } catch (_) {
      // Corrupt log is not fatal.
    }
  }

  Future<void> _appendLog(String message, bool ok) async {
    final entry = SyncLogEntry(
        time: DateTime.now().toUtc().toIso8601String(),
        message: message,
        ok: ok);
    final updated = [entry, ...state.log].take(_maxLog).toList();
    if (mounted) state = state.copyWith(log: updated);
    try {
      await _ref
          .read(databaseProvider)
          .setKv(_kLog, jsonEncode(updated.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  void _onConnectivityChanged(bool online) {
    if (!mounted) return;
    state = state.copyWith(online: online);
    if (online) {
      final auth = _ref.read(authControllerProvider);
      if (auth.mode == AuthMode.online) syncNow();
    }
  }

  Future<void> refreshPending() async {
    try {
      final pending = await _ref.read(databaseProvider).pendingCount();
      if (mounted) state = state.copyWith(pendingCount: pending);
    } catch (_) {}
  }

  /// Debounced sync used after local mutations.
  void scheduleSync({Duration delay = const Duration(milliseconds: 1200)}) {
    _debounce?.cancel();
    _debounce = Timer(delay, _autoSync);
  }

  Future<void> _autoSync() async {
    final auth = _ref.read(authControllerProvider);
    if (auth.mode != AuthMode.online || auth.userId == null) {
      await refreshPending();
      return;
    }
    final online = await _ref.read(connectivityProbeProvider).isOnline();
    if (!online) {
      if (mounted) state = state.copyWith(online: false);
      await refreshPending();
      return;
    }
    await syncNow();
  }

  void onSignedIn() {
    state = state.copyWith(clearError: true, clearSummary: true);
    syncNow();
  }

  void onSignedOut() {
    _debounce?.cancel();
    state = SyncState(
        online: state.online,
        initialized: true,
        log: state.log,
        lastSyncAt: state.lastSyncAt);
    refreshPending();
  }

  /// Runs a full synchronisation. Returns null when the sync could not start.
  Future<SyncResult?> syncNow({bool full = false}) async {
    if (state.syncing) return null;
    final auth = _ref.read(authControllerProvider);
    if (auth.mode != AuthMode.online || auth.userId == null) {
      if (mounted) {
        state = state.copyWith(
            lastError: 'Sign in with an online account to sync.');
      }
      return null;
    }
    final gateway = _ref.read(gatewayProvider);
    if (!gateway.isConfigured) {
      if (mounted) {
        state = state.copyWith(
            lastError:
                'Supabase is not configured. Add your project URL and anon key in Settings.');
      }
      return null;
    }
    final online = await _ref.read(connectivityProbeProvider).isOnline();
    if (!online) {
      if (mounted) {
        state = state.copyWith(
          online: false,
          lastError:
              'You are offline. Changes stay queued on this phone and sync when the connection returns.',
        );
      }
      await refreshPending();
      return null;
    }
    if (mounted) {
      state = state.copyWith(syncing: true, clearError: true, online: true);
    }
    final db = _ref.read(databaseProvider);
    final since = full ? null : await db.getKv(_kLastSync);
    final service = SyncService(db, gateway);
    final result =
        await service.sync(userId: auth.userId!, since: since, full: full);
    if (result.ok && result.startedAt != null) {
      await db.setKv(_kLastSync, result.startedAt!);
      await db.setKv('last_catalog_sync_at', result.startedAt!);
    }
    await _appendLog(result.summary, result.ok);
    final pending = await db.pendingCount();
    if (!mounted) return result;
    state = state.copyWith(
      syncing: false,
      pendingCount: pending,
      lastSyncAt: result.ok ? result.startedAt : state.lastSyncAt,
      lastSummary: result.ok ? result.summary : null,
      lastError: result.ok ? null : (result.error ?? 'Sync failed.'),
    );
    return result;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}

final syncControllerProvider = StateNotifierProvider<SyncController, SyncState>(
    (ref) => SyncController(ref));

/// Read-only view of the sync state for widgets that only need status.
final syncStatusProvider =
    Provider<SyncState>((ref) => ref.watch(syncControllerProvider));
