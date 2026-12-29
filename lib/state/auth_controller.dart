import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/app_database.dart';
import '../data/models/workshop_models.dart';
import '../data/remote/remote_gateway.dart';
import 'core_providers.dart';
import 'sync_controller.dart';

enum AuthMode { none, guest, online }

class AuthState {
  const AuthState({
    this.mode = AuthMode.none,
    this.userId,
    this.email,
    this.fullName,
    this.workshopName,
    this.phone,
    this.isAdmin = false,
    this.busy = false,
    this.restored = false,
    this.error,
    this.info,
  });

  final AuthMode mode;
  final String? userId;
  final String? email;
  final String? fullName;
  final String? workshopName;
  final String? phone;
  final bool isAdmin;
  final bool busy;

  /// True once the saved session has been restored at startup.
  final bool restored;
  final String? error;
  final String? info;

  bool get isAuthed => mode != AuthMode.none;
  bool get isGuest => mode == AuthMode.guest;
  bool get isOnline => mode == AuthMode.online;

  /// Workspace owner id for local rows. Guest rows use [kGuestUserId] until claimed.
  String get effectiveUserId =>
      mode == AuthMode.guest ? kGuestUserId : (userId ?? kGuestUserId);

  String get displayName {
    final n = fullName?.trim() ?? '';
    if (n.isNotEmpty) return n;
    if (mode == AuthMode.guest) return 'Offline workspace';
    final e = email?.trim() ?? '';
    if (e.isNotEmpty) return e.split('@').first;
    return 'Technician';
  }

  AuthState copyWith({
    AuthMode? mode,
    String? userId,
    String? email,
    String? fullName,
    String? workshopName,
    String? phone,
    bool? isAdmin,
    bool? busy,
    bool? restored,
    String? error,
    bool clearError = false,
    String? info,
    bool clearInfo = false,
  }) =>
      AuthState(
        mode: mode ?? this.mode,
        userId: userId ?? this.userId,
        email: email ?? this.email,
        fullName: fullName ?? this.fullName,
        workshopName: workshopName ?? this.workshopName,
        phone: phone ?? this.phone,
        isAdmin: isAdmin ?? this.isAdmin,
        busy: busy ?? this.busy,
        restored: restored ?? this.restored,
        error: clearError ? null : (error ?? this.error),
        info: clearInfo ? null : (info ?? this.info),
      );
}

class SignUpResult {
  const SignUpResult(
      {required this.success,
      this.needsEmailConfirmation = false,
      this.error,
      this.message});
  final bool success;
  final bool needsEmailConfirmation;
  final String? error;
  final String? message;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._ref) : super(const AuthState()) {
    _restore();
  }

  final Ref _ref;

  AppDatabase get _db => _ref.read(databaseProvider);
  RemoteGateway get _gateway => _ref.read(gatewayProvider);

  static const _kSessionMode = 'session_mode';
  static const _kGuestName = 'guest_name';
  static const _kFullName = 'profile_full_name';
  static const _kWorkshopName = 'profile_workshop_name';
  static const _kPhone = 'profile_phone';
  static const _kEmail = 'profile_email';
  static const _kIsAdmin = 'profile_is_admin';

  Future<void> _restore() async {
    try {
      final db = _ref.read(databaseProvider);
      final mode = await db.getKv(_kSessionMode);
      final gateway = _gateway;
      if (mode == 'online' &&
          gateway.isConfigured &&
          gateway.currentUserId != null) {
        final uid = gateway.currentUserId!;
        final fullName = await db.getKv(_kFullName);
        final workshop = await db.getKv(_kWorkshopName);
        final phone = await db.getKv(_kPhone);
        final email = await db.getKv(_kEmail) ?? gateway.currentUserEmail;
        final admin = (await db.getKv(_kIsAdmin)) == '1';
        if (!mounted) return;
        state = AuthState(
          mode: AuthMode.online,
          userId: uid,
          email: email,
          fullName: fullName,
          workshopName: workshop,
          phone: phone,
          isAdmin: admin,
          restored: true,
        );
        // Refresh cached profile in the background (best effort).
        refreshProfile();
        return;
      }
      if (mode == 'guest') {
        final guestName = await db.getKv(_kGuestName);
        if (!mounted) return;
        state = AuthState(
            mode: AuthMode.guest,
            fullName: guestName ?? 'Offline workspace',
            restored: true);
        return;
      }
      // Stored "online" session without a valid Supabase session -> fall back to signed out.
      await db.removeKv(_kSessionMode);
      if (!mounted) return;
      state = const AuthState(restored: true);
    } catch (_) {
      if (!mounted) return;
      state = const AuthState(restored: true);
    }
  }

  Future<void> _cacheProfile(
      {String? fullName,
      String? workshopName,
      String? phone,
      String? email,
      bool? isAdmin}) async {
    if (fullName != null) await _db.setKv(_kFullName, fullName);
    if (workshopName != null) await _db.setKv(_kWorkshopName, workshopName);
    if (phone != null) await _db.setKv(_kPhone, phone);
    if (email != null) await _db.setKv(_kEmail, email);
    if (isAdmin != null) await _db.setKv(_kIsAdmin, isAdmin ? '1' : '0');
  }

  Future<void> _clearCachedProfile() async {
    for (final k in [
      _kFullName,
      _kWorkshopName,
      _kPhone,
      _kEmail,
      _kIsAdmin,
      _kGuestName,
      _kSessionMode
    ]) {
      await _db.removeKv(k);
    }
  }

  /// Enters the offline guest workspace. All data stays on this phone until claimed by an account.
  Future<void> continueOffline({String? workshopName}) async {
    final name = (workshopName?.trim().isNotEmpty ?? false)
        ? workshopName!.trim()
        : 'Offline workspace';
    await _db.setKv(_kSessionMode, 'guest');
    await _db.setKv(_kGuestName, name);
    if (!mounted) return;
    state = AuthState(mode: AuthMode.guest, fullName: name, restored: true);
    _ref.read(syncControllerProvider.notifier).refreshPending();
  }

  /// Returns null on success, otherwise a user-presentable error message.
  Future<String?> signIn(String email, String password) async {
    final gateway = _gateway;
    if (!gateway.isConfigured) {
      return 'Supabase is not configured yet. Add your project URL and anon key in Settings, or continue offline.';
    }
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      final user = await gateway.signIn(email, password);
      await _db.setKv(_kSessionMode, 'online');
      await _cacheProfile(
        fullName: user.fullName ?? '',
        workshopName: user.workshopName ?? '',
        email: user.email,
        isAdmin: user.isAdmin,
      );
      if (!mounted) return null;
      state = AuthState(
        mode: AuthMode.online,
        userId: user.id,
        email: user.email,
        fullName: user.fullName,
        workshopName: user.workshopName,
        isAdmin: user.isAdmin,
        restored: true,
      );
      _ref.read(syncControllerProvider.notifier).onSignedIn();
      return null;
    } on RemoteException catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: e.message);
      return e.message;
    } catch (e) {
      final msg = 'Sign-in failed: $e';
      if (mounted) state = state.copyWith(busy: false, error: msg);
      return msg;
    }
  }

  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    required String workshopName,
  }) async {
    final gateway = _gateway;
    if (!gateway.isConfigured) {
      return const SignUpResult(
        success: false,
        error:
            'Supabase is not configured yet. Add your project URL and anon key in Settings, or continue offline.',
      );
    }
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      final outcome = await gateway.signUp(
        email: email,
        password: password,
        fullName: fullName,
        workshopName: workshopName,
      );
      if (outcome.needsEmailConfirmation) {
        if (mounted) state = state.copyWith(busy: false);
        return const SignUpResult(
          success: true,
          needsEmailConfirmation: true,
          message:
              'Account created. Open the confirmation link Supabase emailed you, then sign in.',
        );
      }
      final user = outcome.user!;
      await _db.setKv(_kSessionMode, 'online');
      await _cacheProfile(
        fullName: user.fullName ?? fullName,
        workshopName: user.workshopName ?? workshopName,
        email: user.email,
        isAdmin: user.isAdmin,
      );
      if (mounted) {
        state = AuthState(
          mode: AuthMode.online,
          userId: user.id,
          email: user.email,
          fullName: user.fullName ?? fullName,
          workshopName: user.workshopName ?? workshopName,
          isAdmin: user.isAdmin,
          restored: true,
        );
      }
      _ref.read(syncControllerProvider.notifier).onSignedIn();
      return const SignUpResult(success: true);
    } on RemoteException catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: e.message);
      return SignUpResult(success: false, error: e.message);
    } catch (e) {
      final msg = 'Registration failed: $e';
      if (mounted) state = state.copyWith(busy: false, error: msg);
      return SignUpResult(success: false, error: msg);
    }
  }

  Future<String?> resetPassword(String email) async {
    final gateway = _gateway;
    if (!gateway.isConfigured) {
      return 'Supabase is not configured yet. Add your project URL and anon key in Settings first.';
    }
    state = state.copyWith(busy: true, clearError: true, clearInfo: true);
    try {
      await gateway.resetPassword(email);
      if (mounted) state = state.copyWith(busy: false);
      return null;
    } on RemoteException catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: e.message);
      return e.message;
    } catch (e) {
      if (mounted) state = state.copyWith(busy: false, error: '$e');
      return '$e';
    }
  }

  Future<void> signOut() async {
    final wasOnline = state.mode == AuthMode.online;
    if (wasOnline && _gateway.isConfigured) {
      try {
        await _gateway.signOut();
      } catch (_) {
        // Local sign-out must succeed even if the network call fails.
      }
    }
    await _clearCachedProfile();
    _ref.read(syncControllerProvider.notifier).onSignedOut();
    if (!mounted) return;
    state = const AuthState(restored: true);
  }

  /// Updates the profile. Returns null on success or an error message.
  Future<String?> updateProfile(
      {String? fullName, String? workshopName, String? phone}) async {
    final name = fullName?.trim();
    final workshop = workshopName?.trim();
    final phoneValue = phone?.trim();
    if (state.mode == AuthMode.guest) {
      if (workshop != null && workshop.isNotEmpty) {
        await _db.setKv(_kGuestName, workshop);
        if (mounted) {
          state = state.copyWith(fullName: workshop, clearError: true);
        }
      }
      return null;
    }
    if (state.mode != AuthMode.online) return 'Not signed in.';
    final gateway = _gateway;
    if (!gateway.isConfigured) return 'Supabase is not configured.';
    try {
      await gateway.updateProfile(
          fullName: name, workshopName: workshop, phone: phoneValue);
      await _cacheProfile(
          fullName: name, workshopName: workshop, phone: phoneValue);
      if (mounted) {
        state = state.copyWith(
          fullName: name ?? state.fullName,
          workshopName: workshop ?? state.workshopName,
          phone: phoneValue ?? state.phone,
          clearError: true,
        );
      }
      return null;
    } on RemoteException catch (e) {
      if (mounted) state = state.copyWith(error: e.message);
      return e.message;
    } catch (e) {
      return 'Could not update profile: $e';
    }
  }

  Future<void> refreshProfile() async {
    if (state.mode != AuthMode.online) return;
    final gateway = _gateway;
    if (!gateway.isConfigured || gateway.currentUserId == null) return;
    try {
      final profile = await gateway.fetchProfile();
      final admin = await gateway.isAdmin();
      final fullName = (profile?['full_name'] as String?)?.trim();
      final workshop = (profile?['workshop_name'] as String?)?.trim();
      final phone = (profile?['phone'] as String?)?.trim();
      await _cacheProfile(
          fullName: fullName,
          workshopName: workshop,
          phone: phone,
          isAdmin: admin);
      if (!mounted) return;
      state = state.copyWith(
        fullName: fullName,
        workshopName: workshop,
        phone: phone,
        isAdmin: admin,
      );
    } catch (_) {
      // Best effort: keep cached values.
    }
  }

  /// Moves offline guest workspace rows into the signed-in account and queues them for sync.
  Future<int> claimGuestData() async {
    if (state.mode != AuthMode.online || state.userId == null) return 0;
    final repo = _ref.read(workshopRepositoryProvider);
    final moved = await repo.claimGuestData(state.userId!);
    _ref.read(syncControllerProvider.notifier).refreshPending();
    _ref
        .read(syncControllerProvider.notifier)
        .scheduleSync(delay: const Duration(milliseconds: 300));
    return moved;
  }

  Future<int> guestDataCount() async {
    final repo = _ref.read(workshopRepositoryProvider);
    final summary = await repo.guestDataSummary();
    return summary.values.fold<int>(0, (a, b) => a + b);
  }

  void clearMessages() {
    if (mounted) state = state.copyWith(clearError: true, clearInfo: true);
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
    (ref) => AuthController(ref));
