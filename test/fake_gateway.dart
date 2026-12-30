import 'package:phone_master_pro/data/remote/remote_gateway.dart';

/// Configurable stand-in for [RemoteGateway] used by the auth and widget tests.
///
/// It mirrors the parts of the server contract that matter for administrator-controlled
/// authentication:
/// * [signIn] throws [signInError] when set; otherwise it asks [isAdmin] (like
///   `SupabaseGateway.signIn` asks the database) before returning the signed-in user;
/// * [admin] is the "database role" read by [isAdmin], which counts every check;
/// * there is no sign-up method at all, because the production gateway has none.
class ScriptedGateway implements RemoteGateway {
  ScriptedGateway({
    this.userId,
    this.email = 'owner@example.com',
    this.admin = false,
    this.configured = true,
  });

  /// Current auth session user id; null means signed out.
  String? userId;
  String email;

  /// Role as stored in `public.user_roles` (the database is the source of truth).
  bool admin;
  bool configured;

  RemoteException? signInError;
  RemoteException? adminError;
  RemoteException? resetError;

  int signInCalls = 0;
  int signOutCalls = 0;
  int resetCalls = 0;
  int adminChecks = 0;
  String? lastSignInEmail;
  String? lastResetEmail;
  Map<String, dynamic>? profile;

  @override
  bool get isConfigured => configured;

  @override
  String? get currentUserId => userId;

  @override
  String? get currentUserEmail => userId == null ? null : email;

  @override
  Future<RemoteUser> signIn(String email, String password) async {
    signInCalls++;
    lastSignInEmail = email;
    final error = signInError;
    if (error != null) throw error;
    final id = userId ?? 'acct-owner';
    userId = id;
    this.email = email.trim();
    final isAdminRole = await isAdmin();
    return RemoteUser(
      id: id,
      email: this.email,
      fullName: profile?['full_name'] as String? ?? 'Owner',
      workshopName: profile?['workshop_name'] as String?,
      isAdmin: isAdminRole,
    );
  }

  @override
  Future<bool> isAdmin() async {
    adminChecks++;
    final error = adminError;
    if (error != null) throw error;
    if (userId == null) return false;
    return admin;
  }

  @override
  Future<void> resetPassword(String email) async {
    resetCalls++;
    lastResetEmail = email;
    final error = resetError;
    if (error != null) throw error;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    userId = null;
  }

  @override
  Future<Map<String, dynamic>?> fetchProfile() async =>
      profile == null ? null : Map<String, dynamic>.from(profile!);

  @override
  Future<void> updateProfile(
      {String? fullName, String? workshopName, String? phone}) async {
    final next = <String, dynamic>{...?profile};
    if (fullName != null) next['full_name'] = fullName;
    if (workshopName != null) next['workshop_name'] = workshopName;
    if (phone != null) next['phone'] = phone;
    profile = next;
  }

  // The tests using this fake do not exercise sync payloads: every table is empty and
  // writes succeed without storing anything.
  @override
  Future<void> pushRows(String table, List<Map<String, dynamic>> rows,
      {String onConflict = 'id', bool ignoreDuplicates = false}) async {}

  @override
  Future<void> deleteRows(String table, List<String> ids) async {}

  @override
  Future<List<Map<String, dynamic>>> pullUserRows(String table, String userId,
          {String? since}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> pullCatalogRows(String table,
          {String? since}) async =>
      const [];
}
