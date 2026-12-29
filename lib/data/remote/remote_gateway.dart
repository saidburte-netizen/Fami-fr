import 'package:supabase_flutter/supabase_flutter.dart';

/// Error raised for expected, user-presentable remote failures.
class RemoteException implements Exception {
  RemoteException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RemoteUser {
  const RemoteUser({
    required this.id,
    required this.email,
    this.fullName,
    this.workshopName,
    this.isAdmin = false,
  });

  final String id;
  final String email;
  final String? fullName;
  final String? workshopName;
  final bool isAdmin;
}

class SignUpOutcome {
  const SignUpOutcome({this.user, required this.needsEmailConfirmation});
  final RemoteUser? user;
  final bool needsEmailConfirmation;
}

/// Abstraction over the Supabase backend so the sync engine can be tested with a fake
/// gateway (see `test/sync_service_test.dart`) without any network access.
abstract class RemoteGateway {
  bool get isConfigured;
  String? get currentUserId;
  String? get currentUserEmail;

  Future<RemoteUser> signIn(String email, String password);
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String fullName,
    required String workshopName,
  });
  Future<void> resetPassword(String email);
  Future<void> signOut();

  Future<bool> isAdmin();
  Future<Map<String, dynamic>?> fetchProfile();
  Future<void> updateProfile(
      {String? fullName, String? workshopName, String? phone});

  /// Upserts rows. [onConflict] defaults to `id`.
  Future<void> pushRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String onConflict = 'id',
    bool ignoreDuplicates = false,
  });

  /// Hard-deletes rows by id (used for favorites and download records).
  Future<void> deleteRows(String table, List<String> ids);

  /// Pulls rows for a user-owned table changed after [since] (ISO-8601, nullable = everything).
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
      {String? since});

  /// Pulls shared catalog rows changed after [since]. Tables without `updated_at` are fetched in full.
  Future<List<Map<String, dynamic>>> pullCatalogRows(String table,
      {String? since});
}

/// Used when no Supabase project is configured: every remote call fails with a clear message.
class UnconfiguredGateway implements RemoteGateway {
  const UnconfiguredGateway();

  Never _fail() => throw RemoteException(
        'Supabase is not configured. Add your project URL and anon key in Settings > Server & sync.',
      );

  @override
  bool get isConfigured => false;
  @override
  String? get currentUserId => null;
  @override
  String? get currentUserEmail => null;
  @override
  Future<RemoteUser> signIn(String email, String password) async => _fail();
  @override
  Future<SignUpOutcome> signUp(
          {required String email,
          required String password,
          required String fullName,
          required String workshopName}) async =>
      _fail();
  @override
  Future<void> resetPassword(String email) async => _fail();
  @override
  Future<void> signOut() async {}
  @override
  Future<bool> isAdmin() async => false;
  @override
  Future<Map<String, dynamic>?> fetchProfile() async => null;
  @override
  Future<void> updateProfile(
          {String? fullName, String? workshopName, String? phone}) async =>
      _fail();
  @override
  Future<void> pushRows(String table, List<Map<String, dynamic>> rows,
          {String onConflict = 'id', bool ignoreDuplicates = false}) async =>
      _fail();
  @override
  Future<void> deleteRows(String table, List<String> ids) async => _fail();
  @override
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
          {String? since}) async =>
      _fail();
  @override
  Future<List<Map<String, dynamic>>> pullCatalogRows(String table,
          {String? since}) async =>
      _fail();
}

/// Supabase implementation. RLS on the server is the final authority on what a user may read or write.
class SupabaseGateway implements RemoteGateway {
  SupabaseGateway(this._client);

  final SupabaseClient _client;

  @override
  bool get isConfigured => true;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  String? get currentUserEmail => _client.auth.currentUser?.email;

  static RemoteException _mapError(Object error) {
    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login credentials')) {
        return RemoteException('Incorrect email or password.');
      }
      if (msg.contains('email not confirmed')) {
        return RemoteException(
            'Confirm your email address first using the link Supabase sent you.');
      }
      if (msg.contains('already registered') ||
          msg.contains('already been registered')) {
        return RemoteException(
            'An account with this email already exists. Sign in instead.');
      }
      if (msg.contains('rate limit') || msg.contains('too many')) {
        return RemoteException(
            'Too many attempts. Wait a moment and try again.');
      }
      if (msg.contains('failed host lookup') ||
          msg.contains('socket') ||
          msg.contains('network')) {
        return RemoteException(
            'No connection to the server. Check your internet connection and try again.');
      }
      return RemoteException(error.message);
    }
    if (error is PostgrestException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('row-level security') || error.code == '42501') {
        return RemoteException(
            'The server refused this change (row-level security). Check that your account has permission.');
      }
      if (msg.contains('duplicate key') || error.code == '23505') {
        return RemoteException(
            'A conflicting record already exists on the server. Sync again to merge it.');
      }
      if (msg.contains('failed host lookup') || msg.contains('socket')) {
        return RemoteException('No connection to the server.');
      }
      return RemoteException('Server error: ${error.message}');
    }
    final text = error.toString();
    if (text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('ClientException')) {
      return RemoteException(
          'No connection to the server. Check your internet connection and try again.');
    }
    return RemoteException('Unexpected server error: $text');
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RemoteException {
      rethrow;
    } catch (error) {
      throw _mapError(error);
    }
  }

  Future<RemoteUser> _loadUser(User user) async {
    final profile = await fetchProfile();
    final admin = await isAdmin();
    return RemoteUser(
      id: user.id,
      email: user.email ?? '',
      fullName: (profile?['full_name'] as String?) ??
          (user.userMetadata?['full_name'] as String?),
      workshopName: (profile?['workshop_name'] as String?) ??
          (user.userMetadata?['workshop_name'] as String?),
      isAdmin: admin,
    );
  }

  @override
  Future<RemoteUser> signIn(String email, String password) => _guard(() async {
        final res = await _client.auth
            .signInWithPassword(email: email.trim(), password: password);
        final user = res.user;
        if (user == null) {
          throw RemoteException(
              'Sign-in failed. Check your credentials and try again.');
        }
        return _loadUser(user);
      });

  @override
  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String fullName,
    required String workshopName,
  }) =>
      _guard(() async {
        final res = await _client.auth.signUp(
          email: email.trim(),
          password: password,
          data: {
            'full_name': fullName.trim(),
            'workshop_name': workshopName.trim()
          },
        );
        final user = res.user;
        if (user == null) {
          throw RemoteException('Registration failed. Please try again.');
        }
        if (res.session == null) {
          return const SignUpOutcome(needsEmailConfirmation: true);
        }
        return SignUpOutcome(
            user: await _loadUser(user), needsEmailConfirmation: false);
      });

  @override
  Future<void> resetPassword(String email) => _guard(() async {
        await _client.auth.resetPasswordForEmail(email.trim());
      });

  @override
  Future<void> signOut() => _guard(() async {
        await _client.auth.signOut();
      });

  @override
  Future<bool> isAdmin() async {
    final uid = currentUserId;
    if (uid == null) return false;
    try {
      final row = await _client
          .from('user_roles')
          .select('role')
          .eq('user_id', uid)
          .maybeSingle();
      return row != null && row['role'] == 'admin';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>?> fetchProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;
    try {
      final row =
          await _client.from('profiles').select().eq('id', uid).maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> updateProfile(
          {String? fullName, String? workshopName, String? phone}) =>
      _guard(() async {
        final uid = currentUserId;
        if (uid == null) throw RemoteException('Sign in first.');
        final patch = <String, dynamic>{
          if (fullName != null) 'full_name': fullName.trim(),
          if (workshopName != null) 'workshop_name': workshopName.trim(),
          if (phone != null)
            'phone': phone.trim().isEmpty ? null : phone.trim(),
        };
        if (patch.isEmpty) return;
        await _client.from('profiles').update(patch).eq('id', uid);
      });

  @override
  Future<void> pushRows(
    String table,
    List<Map<String, dynamic>> rows, {
    String onConflict = 'id',
    bool ignoreDuplicates = false,
  }) =>
      _guard(() async {
        if (rows.isEmpty) return;
        await _client.from(table).upsert(rows,
            onConflict: onConflict, ignoreDuplicates: ignoreDuplicates);
      });

  @override
  Future<void> deleteRows(String table, List<String> ids) => _guard(() async {
        if (ids.isEmpty) return;
        await _client.from(table).delete().inFilter('id', ids);
      });

  static const Set<String> _tablesWithUpdatedAt = {
    'customers',
    'repair_jobs',
    'repair_history',
    'device_connections',
    'downloads',
    'audit_logs',
    'brands',
    'processors',
    'devices',
    'firmware',
    'firmware_download_sources',
    'drivers',
    'servicing_tools',
    'diagnostic_categories',
    'diagnostic_procedures',
    'repair_guides',
    'fault_codes',
    'announcements',
    'application_settings',
  };

  @override
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
          {String? since}) =>
      _guard(() async {
        var query = _client.from(table).select().eq('user_id', userId);
        if (since != null &&
            since.isNotEmpty &&
            _tablesWithUpdatedAt.contains(table)) {
          query = query.gt('updated_at', since);
        }
        final rows = await query.order('created_at', ascending: true);
        return rows.map((r) => Map<String, dynamic>.from(r)).toList();
      });

  @override
  Future<List<Map<String, dynamic>>> pullCatalogRows(String table,
          {String? since}) =>
      _guard(() async {
        var query = _client.from(table).select();
        if (table == 'application_settings') {
          if (since != null && since.isNotEmpty) {
            query = query.gt('updated_at', since);
          }
          final rows = await query.order('key', ascending: true);
          return rows.map((r) => Map<String, dynamic>.from(r)).toList();
        }
        if (since != null &&
            since.isNotEmpty &&
            _tablesWithUpdatedAt.contains(table)) {
          query = query.gt('updated_at', since);
        }
        final rows = await query.order('id', ascending: true);
        return rows.map((r) => Map<String, dynamic>.from(r)).toList();
      });
}
