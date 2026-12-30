import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/app/bootstrap.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:phone_master_pro/data/remote/remote_gateway.dart';
import 'package:phone_master_pro/state/auth_controller.dart';
import 'package:phone_master_pro/state/core_providers.dart';

import 'fake_gateway.dart';
import 'helpers.dart';

class _FakeConnectivity implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onChanged => const Stream<bool>.empty();
}

Future<AppDatabase> _openDb([Map<String, String> kv = const {}]) async {
  final db = await openTestDb();
  for (final e in kv.entries) {
    await db.setKv(e.key, e.value);
  }
  return db;
}

ProviderContainer _container(AppDatabase db, ScriptedGateway gateway) {
  final container = ProviderContainer(overrides: [
    bootstrapProvider.overrideWithValue(Bootstrap(database: db)),
    gatewayProvider.overrideWithValue(gateway),
    connectivityProbeProvider.overrideWithValue(_FakeConnectivity()),
  ]);
  addTearDown(container.dispose);
  addTearDown(db.close);
  return container;
}

/// Reads the controller and waits until the asynchronous startup restore finished.
Future<AuthController> _restored(ProviderContainer container) async {
  final ctrl = container.read(authControllerProvider.notifier);
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!ctrl.state.restored && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(ctrl.state.restored, isTrue, reason: 'auth restore did not finish');
  return ctrl;
}

/// Lets best-effort background work (role verification, sync) settle.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 120));

void main() {
  group('administrator-controlled authentication', () {
    test(
        'sign-in loads the admin role from the database, never from local storage',
        () async {
      // A stale/tampered local role hint from an older version or manual edit.
      final db = await _openDb({'profile_is_admin': '1'});
      final gateway = ScriptedGateway(admin: false);
      final container = _container(db, gateway);
      final ctrl = await _restored(container);
      expect(ctrl.state.mode, AuthMode.none);

      final error = await ctrl.signIn('owner@example.com', 'correct-horse-1');
      expect(error, isNull);
      expect(gateway.signInCalls, 1);
      expect(ctrl.state.mode, AuthMode.online);
      expect(ctrl.state.userId, 'acct-owner');
      expect(ctrl.state.isAdmin, isFalse,
          reason: 'a local profile_is_admin flag must never grant admin');
      expect(gateway.adminChecks, 1);
      expect(await db.getKv('profile_is_admin'), isNull,
          reason: 'the legacy role cache must be purged on sign-in');
      await _settle();

      // The role is read from the database again on every refresh.
      gateway.admin = true;
      await ctrl.refreshProfile();
      expect(ctrl.state.isAdmin, isTrue);
      expect(gateway.adminChecks, 2);

      // A role revoked on the server takes effect after the next verification.
      gateway.admin = false;
      await ctrl.refreshProfile();
      expect(ctrl.state.isAdmin, isFalse);
      expect(gateway.adminChecks, 3);
      await _settle();
    });

    test('sign-in stores no admin role in local storage', () async {
      final db = await _openDb();
      final gateway = ScriptedGateway(admin: true);
      final container = _container(db, gateway);
      final ctrl = await _restored(container);

      expect(await ctrl.signIn('owner@example.com', 'correct-horse-1'), isNull);
      expect(ctrl.state.isAdmin, isTrue);
      expect(await db.getKv('profile_is_admin'), isNull);
      // Revoking in the "database" and signing in again yields a non-admin session.
      await ctrl.signOut();
      gateway.admin = false;
      expect(await ctrl.signIn('owner@example.com', 'correct-horse-1'), isNull);
      expect(ctrl.state.isAdmin, isFalse);
      await _settle();
    });

    test(
        'a restored session starts non-admin and is verified with the database',
        () async {
      final db = await _openDb({
        'session_mode': 'online',
        'profile_email': 'owner@example.com',
        'profile_full_name': 'Owner',
        'profile_is_admin': '1', // legacy/stale flag: must be ignored
      });
      final gateway = ScriptedGateway(userId: 'acct-owner', admin: false);
      final container = _container(db, gateway);
      final ctrl = await _restored(container);
      await _settle();

      expect(ctrl.state.mode, AuthMode.online);
      expect(ctrl.state.userId, 'acct-owner');
      expect(ctrl.state.isAdmin, isFalse,
          reason: 'restore must fail closed until the database confirms admin');
      expect(gateway.adminChecks, greaterThanOrEqualTo(1));

      // Once the database confirms the role, admin access turns on.
      gateway.admin = true;
      await ctrl.refreshProfile();
      expect(ctrl.state.isAdmin, isTrue);
      await _settle();
    });

    test('a failed role check on restore keeps admin access off (fail closed)',
        () async {
      final db = await _openDb({
        'session_mode': 'online',
        'profile_email': 'owner@example.com',
      });
      final gateway = ScriptedGateway(userId: 'acct-owner', admin: true)
        ..adminError = RemoteException('No connection to the server.');
      final container = _container(db, gateway);
      final ctrl = await _restored(container);
      await _settle();

      expect(ctrl.state.mode, AuthMode.online);
      expect(ctrl.state.isAdmin, isFalse);
      expect(gateway.adminChecks, 1);

      // Retrying later, once the database answers, grants the verified role.
      gateway.adminError = null;
      await ctrl.refreshProfile();
      expect(ctrl.state.isAdmin, isTrue);
      await _settle();
    });

    test('sign-in fails closed when the database role cannot be verified',
        () async {
      final db = await _openDb();
      final gateway = ScriptedGateway(admin: true)
        ..adminError = RemoteException(
            'The server refused this action (row-level security).');
      final container = _container(db, gateway);
      final ctrl = await _restored(container);

      final error = await ctrl.signIn('owner@example.com', 'correct-horse-1');
      expect(error, contains('row-level security'));
      expect(ctrl.state.mode, AuthMode.none);
      expect(ctrl.state.isAuthed, isFalse);
      expect(ctrl.state.isAdmin, isFalse);
      expect(ctrl.state.busy, isFalse);
    });

    test('failed sign-in returns the clear message and stays signed out',
        () async {
      final db = await _openDb();
      const message = 'Sign-in failed: the email or password is incorrect, '
          'or no account exists for this email. Accounts are created by the '
          'project administrator in Supabase - ask the administrator if you need access.';
      final gateway = ScriptedGateway()..signInError = RemoteException(message);
      final container = _container(db, gateway);
      final ctrl = await _restored(container);

      final error = await ctrl.signIn('nobody@example.com', 'wrong-password-1');
      expect(error, message);
      expect(ctrl.state.mode, AuthMode.none);
      expect(ctrl.state.isAuthed, isFalse);
      expect(ctrl.state.isAdmin, isFalse);
      expect(ctrl.state.busy, isFalse);
      expect(ctrl.state.error, message);

      // An unconfigured backend never reaches the server and explains how to proceed.
      gateway.configured = false;
      final unconfigured =
          await ctrl.signIn('owner@example.com', 'correct-horse-1');
      expect(unconfigured, contains('not configured'));
      expect(ctrl.state.mode, AuthMode.none);
      expect(gateway.signInCalls, 1);
    });

    test('sign-out clears the session, role and cached profile', () async {
      final db = await _openDb();
      final gateway = ScriptedGateway(admin: true);
      final container = _container(db, gateway);
      final ctrl = await _restored(container);

      expect(await ctrl.signIn('owner@example.com', 'correct-horse-1'), isNull);
      expect(ctrl.state.isAdmin, isTrue);
      await _settle();

      await ctrl.signOut();
      expect(gateway.signOutCalls, 1);
      expect(ctrl.state.mode, AuthMode.none);
      expect(ctrl.state.isAuthed, isFalse);
      expect(ctrl.state.isAdmin, isFalse);
      expect(ctrl.state.userId, isNull);
      expect(await db.getKv('session_mode'), isNull);
      expect(await db.getKv('profile_email'), isNull);
      expect(await db.getKv('profile_is_admin'), isNull);
      await _settle();
    });

    test('password reset is delegated to the backend and surfaces its errors',
        () async {
      final db = await _openDb();
      final gateway = ScriptedGateway();
      final container = _container(db, gateway);
      final ctrl = await _restored(container);

      expect(await ctrl.resetPassword('owner@example.com'), isNull);
      expect(gateway.resetCalls, 1);
      expect(gateway.lastResetEmail, 'owner@example.com');
      expect(ctrl.state.busy, isFalse);

      gateway.resetError =
          RemoteException('Too many attempts. Wait a moment and try again.');
      expect(await ctrl.resetPassword('owner@example.com'),
          'Too many attempts. Wait a moment and try again.');
      expect(ctrl.state.busy, isFalse);
      expect(ctrl.state.error, contains('Too many attempts'));

      gateway.configured = false;
      expect(await ctrl.resetPassword('owner@example.com'),
          contains('not configured'));
    });
  });
}
