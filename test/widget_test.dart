import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/app/app.dart';
import 'package:phone_master_pro/app/bootstrap.dart';
import 'package:phone_master_pro/data/local/app_database.dart';
import 'package:phone_master_pro/data/models/workshop_models.dart';
import 'package:phone_master_pro/state/core_providers.dart';
import 'package:phone_master_pro/state/sync_controller.dart';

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
}

extension on Element {
  ProviderContainer readProviderContainer() =>
      ProviderScope.containerOf(this, listen: false);
}
