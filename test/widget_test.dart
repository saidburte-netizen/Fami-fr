import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/app/app.dart';
import 'package:phone_master_pro/app/bootstrap.dart';
import 'package:phone_master_pro/app/router.dart';
import 'package:phone_master_pro/app/routes.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:phone_master_pro/data/models/workshop_models.dart';
import 'package:phone_master_pro/data/remote/remote_gateway.dart';
import 'package:phone_master_pro/state/auth_controller.dart';
import 'package:phone_master_pro/state/core_providers.dart';
import 'package:phone_master_pro/state/sync_controller.dart';
import 'package:phone_master_pro/widgets/common.dart';

import 'fake_gateway.dart';
import 'helpers.dart';

class _FakeConnectivity implements ConnectivityProbe {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onChanged => const Stream<bool>.empty();
}

Future<AppDatabase> _startApp(
  WidgetTester tester, {
  Map<String, String> kv = const {},
  ScriptedGateway? gateway,
}) async {
  // A tablet-ish surface so dashboards and forms lay out without overflow.
  tester.view.physicalSize = const Size(1100, 1500);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  // Real database work must run outside the fake-async zone used by testWidgets.
  final db = (await tester.runAsync(() async {
    final d = await openTestDb();
    for (final e in kv.entries) {
      await d.setKv(e.key, e.value);
    }
    return d;
  }))!;
  addTearDown(db.close);
  final container = ProviderContainer(overrides: [
    bootstrapProvider.overrideWithValue(Bootstrap(database: db)),
    connectivityProbeProvider.overrideWithValue(_FakeConnectivity()),
    if (gateway != null) gatewayProvider.overrideWithValue(gateway),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const PhoneMasterProApp(),
  ));
  await tester.pumpAndSettle();
  return db;
}

const _guestKv = {
  'onboarding_seen': '1',
  'session_mode': 'guest',
  'guest_name': 'Bench One',
};

void main() {
  testWidgets(
      'first run: onboarding -> login -> offline workspace -> dashboard',
      (tester) async {
    await _startApp(tester);

    // Splash routes to onboarding on a fresh install.
    expect(find.text('Your repair bench, fully offline'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Guided diagnostics that check first'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Flashing belongs on the workstation'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    // Login screen with the offline route available.
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Continue offline'), findsOneWidget);

    await tester.tap(find.text('Continue offline'));
    await tester.pumpAndSettle();
    expect(find.text('Open offline workspace'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Bench One');
    await tester.tap(find.text('Start working'));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.textContaining('Bench One'), findsWidgets);
    // Five-tab shell is present.
    for (final label in ['Home', 'Devices', 'Jobs', 'Library', 'More']) {
      expect(find.text(label), findsWidgets, reason: 'tab $label');
    }
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('guest can create a repair job offline and it is queued for sync',
      (tester) async {
    final db = await _startApp(tester, kv: _guestKv);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    // Dashboard is shown for the restored guest workspace.
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.textContaining('Bench One'), findsWidgets);

    await tester.tap(find.text('Jobs').last);
    await tester.pumpAndSettle();
    expect(find.text('Repair jobs'), findsOneWidget);
    expect(find.text('No repair jobs yet'), findsOneWidget);

    await tester.tap(find.text('New job'));
    await tester.pumpAndSettle();
    expect(find.text('New repair job'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Device label *'), 'Google Pixel 6');
    await tester.enterText(find.widgetWithText(TextFormField, 'Reported issue'),
        'Bootloop after update');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Last 4 digits of IMEI / serial'),
        '4821');
    await tester.pump();

    final createButton = find.text('Create job');
    await tester.scrollUntilVisible(createButton, 250,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(createButton);
    await tester.pumpAndSettle();

    // Lands on the job detail screen with the saved data.
    expect(find.text('Google Pixel 6'), findsWidgets);
    expect(find.text('Bootloop after update'), findsWidgets);

    // Persisted locally for the guest workspace and queued (job + history entry).
    final repo = container.read(workshopRepositoryProvider);
    final jobs = await repo.jobs(kGuestUserId);
    expect(jobs, hasLength(1));
    expect(jobs.single.status, 'intake');
    expect(jobs.single.imeiTail, '4821');
    expect(jobs.single.deviceLabel, 'Google Pixel 6');
    expect(await repo.recentHistory(kGuestUserId), hasLength(1));
    expect(await db.pendingCount(), 2);
    final sync = container.read(syncControllerProvider);
    expect(sync.pendingCount, 2);
    expect(sync.online, isTrue);

    // Let the debounced auto-sync timer and the snack bar expire cleanly.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'recovery assistant only offers software advice after the safety checkpoint',
      (tester) async {
    final db = await _startApp(tester, kv: _guestKv);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    await tester.tap(find.text('Devices').last);
    await tester.pumpAndSettle();
    expect(find.text('Devices & diagnostics'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Recovery'));
    await tester.pumpAndSettle();
    expect(find.text('Phone plugged in?'), findsOneWidget);

    final procedure = find.text('Completely dead phone');
    await tester.scrollUntilVisible(procedure, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(procedure);
    await tester.pumpAndSettle();
    expect(find.text('Recovery assistant'), findsOneWidget);

    final start = find.text('Start guided diagnosis');
    await tester.scrollUntilVisible(start, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.text('Guided diagnosis'), findsOneWidget);

    // First node is the safety checkpoint gate.
    expect(
        find.textContaining('Safety checkpoint: basic_checks'), findsOneWidget);
    await tester.tap(find.text('Yes - checks completed'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('No current draw (0.00 A)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No sign of life'));
    await tester.pumpAndSettle();

    // Reached a real outcome through the checkpoint.
    expect(find.text('No power-path activity'), findsWidgets);

    // The session is saved locally (not queued for remote sync).
    final repo = container.read(workshopRepositoryProvider);
    final sessions = await repo.diagnosticSessions(kGuestUserId);
    expect(sessions, hasLength(1));
    expect(sessions.single.procedureSlug, 'completely_dead');
    expect(sessions.single.requiresFlash, isFalse);
    expect(sessions.single.outcomeTitle, 'No power-path activity');
    expect(await db.pendingCount(), 0);

    final viewResult = find.text('View result & next steps');
    await tester.scrollUntilVisible(viewResult, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(viewResult);
    await tester.pumpAndSettle();
    expect(find.text('Diagnostic result'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('library search and flashing center stay offline and never flash',
      (tester) async {
    await _startApp(tester, kv: _guestKv);

    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    expect(find.text('Library'), findsWidgets);

    // Search the bundled offline catalog.
    final search = find.byType(TextField).first;
    await tester.enterText(search, 'bootloop');
    await tester.pumpAndSettle();
    expect(find.textContaining('Bootloop').evaluate(), isNotEmpty);

    // Clear search, then open the workstation flashing workflow.
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    final flashing = find.text('Flashing center');
    await tester.scrollUntilVisible(flashing, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(flashing);
    await tester.pumpAndSettle();
    expect(find.text('Flashing center'), findsWidgets);
    // Honest limitation copy: the app does not flash phones itself.
    expect(find.textContaining('workstation').evaluate(), isNotEmpty);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
      'download tracker: track firmware, update status/checksum, add and remove entries',
      (tester) async {
    final db = await _startApp(tester, kv: _guestKv);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();
    final repo = container.read(workshopRepositoryProvider);

    // Library -> Firmware center -> first Pixel firmware record.
    await tester.tap(find.text('Library').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Firmware center'));
    await tester.pumpAndSettle();
    expect(find.text('Firmware center'), findsWidgets);

    final firmwareCard = find.textContaining('Pixel 6 (oriole)').first;
    await tester.scrollUntilVisible(firmwareCard, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(firmwareCard);
    await tester.pumpAndSettle();
    expect(find.text('Firmware record'), findsWidgets);

    // Track the firmware: one local record, queued for sync, nothing downloaded.
    final track = find.text('Track this firmware');
    await tester.scrollUntilVisible(track, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(track);
    await tester.pumpAndSettle();
    expect(find.text('Download tracker'), findsWidgets);
    expect(find.text('To fetch'), findsWidgets);

    var records = await repo.downloads(kGuestUserId);
    expect(records, hasLength(1));
    expect(records.single.kind, 'firmware');
    expect(records.single.status, 'queued');
    expect(records.single.checksumVerified, isNull);
    expect(records.single.entityId, isNotNull);
    // One queue entry for the download row itself plus its audit trail entry.
    expect(await db.pendingCount(), 2);

    // Update the status through the tracker's bottom sheet.
    await tester.tap(find.text('Update status'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fetching on workstation').last);
    await tester.pumpAndSettle();
    expect(find.text('Fetching on workstation'), findsWidgets);
    records = await repo.downloads(kGuestUserId);
    expect(records.single.status, 'downloading');

    // Add a manual entry that carries a checksum.
    await tester.tap(find.text('Track a download').first);
    await tester.pumpAndSettle();
    expect(find.text('What do you need to fetch?'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Title *'),
        'Pixel 6 schematic notes');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Official source URL'),
        'https://example.com/pixel6-schematic.pdf');
    final sha256 = 'a' * 64;
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Expected checksum (optional)'),
        sha256);
    await tester.pump();
    final addButton = find.text('Add to download tracker');
    await tester.scrollUntilVisible(addButton, 250,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(find.text('Pixel 6 schematic notes'), findsOneWidget);
    expect(find.text('Checksum not checked'), findsOneWidget);
    records = await repo.downloads(kGuestUserId);
    expect(records, hasLength(2));
    final manual =
        records.firstWhere((d) => d.kind == 'firmware' && d.entityId == null);
    expect(manual.status, 'queued');
    expect(manual.checksum, sha256);
    expect(manual.checksumAlgorithm, 'SHA-256');

    // Record the checksum result.
    await tester.tap(find.text('Checksum result'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Matches the official checksum'));
    await tester.pumpAndSettle();
    expect(find.text('Checksum matched'), findsWidgets);
    records = await repo.downloads(kGuestUserId);
    expect(
        records.singleWhere((d) => d.id == manual.id).checksumVerified, isTrue);

    // Remove the manual entry from its own card.
    final manualCard = find.ancestor(
        of: find.text('Pixel 6 schematic notes'),
        matching: find.byType(AppCard));
    final removeButton =
        find.descendant(of: manualCard, matching: find.text('Remove'));
    await tester.scrollUntilVisible(removeButton, 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(removeButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Pixel 6 schematic notes'), findsNothing);
    records = await repo.downloads(kGuestUserId);
    expect(records, hasLength(1));
    expect(records.single.checksumVerified, isNull);

    // Let the debounced auto-sync timer and snack bars expire cleanly.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'sign-in screen has no public account creation; old register links redirect to sign-in',
      (tester) async {
    final gateway = ScriptedGateway(configured: true);
    await _startApp(tester,
        kv: const {'onboarding_seen': '1'}, gateway: gateway);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    expect(find.text('Online account'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Continue offline'), findsOneWidget);
    expect(find.textContaining('no self-registration'), findsOneWidget);
    // No public sign-up affordance anywhere on the screen.
    for (final label in [
      'Create account',
      'Create an account',
      'Sign up',
      'Register',
      'New account',
    ]) {
      expect(find.textContaining(label), findsNothing,
          reason: 'unexpected "$label"');
    }

    // Old /register and /signup links must not open any account-creation screen.
    final router = container.read(routerProvider);
    for (final legacy in ['/register', '/signup']) {
      router.go(legacy);
      await tester.pumpAndSettle();
      expect(find.text('Online account'), findsOneWidget, reason: legacy);
      expect(find.textContaining('Create account'), findsNothing,
          reason: legacy);
      expect(container.read(authControllerProvider).mode, AuthMode.none);
    }
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
      'password recovery opens from sign-in, sends the link and returns',
      (tester) async {
    final gateway = ScriptedGateway(configured: true);
    await _startApp(tester,
        kv: const {'onboarding_seen': '1'}, gateway: gateway);

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset password'), findsOneWidget);
    expect(find.textContaining('no self-registration'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'owner@example.com');
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.text('Check your inbox'), findsOneWidget);
    expect(gateway.resetCalls, 1);
    expect(gateway.lastResetEmail, 'owner@example.com');

    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Online account'), findsOneWidget);
    expect(find.text('Continue offline'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
      'failed sign-in shows a clear message and stays on the sign-in screen',
      (tester) async {
    const message = 'Sign-in failed: the email or password is incorrect, or no '
        'account exists for this email. Accounts are created by the project '
        'administrator in Supabase - ask the administrator if you need access.';
    final gateway = ScriptedGateway(configured: true)
      ..signInError = RemoteException(message);
    await _startApp(tester,
        kv: const {'onboarding_seen': '1'}, gateway: gateway);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'nobody@example.com');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), 'wrong-password-1');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Could not sign in'), findsOneWidget);
    expect(find.text(message), findsWidgets);
    expect(find.text('Online account'), findsOneWidget);
    final auth = container.read(authControllerProvider);
    expect(auth.mode, AuthMode.none);
    expect(auth.isAdmin, isFalse);
    expect(gateway.signInCalls, 1);

    // Let the snack bar and any timers expire cleanly.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'administrator signs in, gets admin tools and signs out back to sign-in',
      (tester) async {
    final gateway = ScriptedGateway(configured: true, admin: true);
    await _startApp(tester,
        kv: const {'onboarding_seen': '1'}, gateway: gateway);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'owner@example.com');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), 'correct-horse-1');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    // Signed in with the role verified against the fake database.
    var auth = container.read(authControllerProvider);
    expect(auth.mode, AuthMode.online);
    expect(auth.userId, 'acct-owner');
    expect(auth.isAdmin, isTrue);
    expect(gateway.adminChecks, greaterThanOrEqualTo(1));
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);

    final router = container.read(routerProvider);
    router.go(Routes.profile);
    await tester.pumpAndSettle();
    expect(find.text('Administrator'), findsOneWidget);
    expect(find.text('owner@example.com'), findsWidgets);

    // Sign out from the profile screen and confirm.
    final signOut = find.text('Sign out');
    await tester.scrollUntilVisible(signOut, 250,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(find.text('Online account'), findsOneWidget);
    expect(find.text('Continue offline'), findsOneWidget);
    auth = container.read(authControllerProvider);
    expect(auth.mode, AuthMode.none);
    expect(auth.isAdmin, isFalse);
    expect(auth.userId, isNull);
    expect(gateway.signOutCalls, 1);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'a signed-in account without the admin role is blocked until the database grants it',
      (tester) async {
    final gateway = ScriptedGateway(configured: true, admin: false);
    await _startApp(tester,
        kv: const {'onboarding_seen': '1'}, gateway: gateway);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'), 'owner@example.com');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), 'correct-horse-1');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(container.read(authControllerProvider).isAdmin, isFalse);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);

    // Direct navigation to the admin-only editor is refused by the screen guard.
    final router = container.read(routerProvider);
    router.go(Routes.firmwareEdit);
    await tester.pumpAndSettle();
    expect(find.text('Firmware editor'), findsOneWidget);
    expect(find.text('Administrator access required'), findsOneWidget);
    expect(find.text('Device identity'), findsNothing);

    // Once the database grants the role, "Re-check access" verifies it and unlocks.
    gateway.admin = true;
    expect(find.text('Re-check access'), findsOneWidget);
    await tester.tap(find.text('Re-check access'));
    await tester.pumpAndSettle();
    expect(container.read(authControllerProvider).isAdmin, isTrue);
    expect(find.text('Administrator access required'), findsNothing);
    expect(find.text('Device identity'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('offline guest profile offers sign-in only, not account creation',
      (tester) async {
    await _startApp(tester, kv: _guestKv);
    final container =
        tester.element(find.byType(PhoneMasterProApp)).readProviderContainer();

    container.read(routerProvider).go(Routes.profile);
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsWidgets);
    expect(find.textContaining('no self-registration'), findsOneWidget);
    expect(find.textContaining('Create account'), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Online account'), findsOneWidget);
    expect(find.textContaining('Create account'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });
}

extension on Element {
  ProviderContainer readProviderContainer() =>
      ProviderScope.containerOf(this, listen: false);
}
