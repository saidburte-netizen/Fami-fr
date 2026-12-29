import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../state/settings_controller.dart';
import '../../state/sync_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/server_config_card.dart';

/// More tab: account, workspace, server & sync, app information.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final sync = ref.watch(syncStatusProvider);
    final theme = Theme.of(context);
    final guestCounts = auth.isOnline
        ? (ref.watch(guestDataSummaryProvider).valueOrNull ??
            const <String, int>{})
        : const <String, int>{};
    final guestTotal = guestCounts.values.fold<int>(0, (a, b) => a + b);
    final downloadList =
        ref.watch(downloadsProvider).valueOrNull ?? const <DownloadRecord>[];
    final openDownloads = downloadList
        .where((d) =>
            d.status == 'queued' ||
            d.status == 'downloading' ||
            d.status == 'verifying')
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('More'),
        actions: const [
          Padding(padding: EdgeInsets.only(right: 8), child: SyncStatusChip())
        ],
      ),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 860,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  onTap: () => context.push(Routes.profile),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            theme.colorScheme.primary.withOpacity(0.85),
                            theme.colorScheme.secondary.withOpacity(0.85)
                          ]),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(Fmt.initials(auth.displayName),
                            style: TextStyle(
                                color: theme.colorScheme.onPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 18)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(auth.displayName,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text(
                              auth.isOnline
                                  ? [
                                      if ((auth.workshopName ?? '')
                                          .trim()
                                          .isNotEmpty)
                                        auth.workshopName!.trim(),
                                      auth.email ?? ''
                                    ].where((s) => s.isNotEmpty).join(' - ')
                                  : 'Offline guest workspace on this phone - not synced until you sign in and claim it.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  height: 1.35),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (auth.isOnline)
                                  Pill('Online account',
                                      tone: 'success',
                                      icon: Icons.cloud_done_outlined),
                                if (auth.isOnline && auth.isAdmin)
                                  const Pill('Administrator',
                                      tone: 'primary',
                                      icon:
                                          Icons.admin_panel_settings_outlined),
                                if (auth.isGuest)
                                  const Pill('Offline guest',
                                      tone: 'neutral',
                                      icon: Icons.phonelink_lock_outlined),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
                if (auth.isOnline && guestTotal > 0) ...[
                  const SizedBox(height: 12),
                  _GuestClaimCard(summary: guestCounts),
                ],
                const SectionHeader(title: 'Workspace'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ActionTile(
                        icon: Icons.usb_rounded,
                        title: 'Connected phones',
                        subtitle:
                            'Scan USB, explain USB modes, probe with ADB (read-only)',
                        onTap: () => context.push(Routes.connectedDevices),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.download_for_offline_outlined,
                        title: 'Download tracker',
                        subtitle: openDownloads == 0
                            ? 'Firmware, schematics and guides to fetch from official sources'
                            : '$openDownloads open item(s) to fetch - checksums and status',
                        onTap: () => context.push(Routes.downloads),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.sync_rounded,
                        title: 'Sync center',
                        subtitle: sync.pendingCount == 0
                            ? 'All local changes synced - last sync ${sync.lastSyncAt == null ? 'never' : Fmt.dateTime(sync.lastSyncAt)}'
                            : '${sync.pendingCount} change(s) waiting to sync${sync.lastError != null ? ' - attention needed' : ''}',
                        onTap: () => context.push(Routes.syncCenter),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.history_rounded,
                        title: 'Repair history & audit log',
                        subtitle: 'Every job change, probe and sync event',
                        onTap: () => context.push(Routes.jobsHistory),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Server & sync settings'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ActionTile(
                        icon: Icons.dns_outlined,
                        title: 'Supabase connection',
                        subtitle: ref
                                .watch(settingsControllerProvider)
                                .supabaseReady
                            ? 'Connected to your project - sign in to sync across devices'
                            : 'Not configured - the app works fully offline without a server',
                        onTap: () => context.push(Routes.settings),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.palette_outlined,
                        title: 'Appearance & preferences',
                        subtitle: 'Theme, onboarding and server configuration',
                        onTap: () => context.push(Routes.settings),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Quick links'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ActionTile(
                        icon: Icons.desktop_windows_rounded,
                        title: 'Flashing center',
                        subtitle:
                            'Workstation workflow, preflight checklist and firmware picker',
                        onTap: () => context.push(Routes.flashing),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.lock_open_rounded,
                        title: 'Unlocking center',
                        subtitle:
                            'Official, owner-authorised unlocking workflows',
                        onTap: () => context.push(Routes.unlocking),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.memory_rounded,
                        title: 'Processor center',
                        subtitle:
                            'Specs, identification, USB modes, recovery notes',
                        onTap: () => context.go(Routes.devices),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.info_outline_rounded,
                        title: 'About Phone Master Pro',
                        subtitle:
                            'Version, capabilities, limitations and safety boundary',
                        onTap: () => context.push(Routes.about),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (auth.isAuthed)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(
                            color: theme.colorScheme.error.withOpacity(0.5))),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context,
                        title: auth.isGuest
                            ? 'Leave offline workspace?'
                            : 'Sign out?',
                        message: auth.isGuest
                            ? 'Your guest workspace stays saved on this phone. You can return to it later, or sign in and claim it.'
                            : 'Local data stays on this phone. Changes that have not synced yet stay queued and will sync after you sign in again as the same user.',
                        confirmLabel:
                            auth.isGuest ? 'Leave workspace' : 'Sign out',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      await ref.read(authControllerProvider.notifier).signOut();
                      refreshData(ref);
                      if (context.mounted) context.go(Routes.login);
                    },
                    icon: Icon(auth.isGuest
                        ? Icons.login_rounded
                        : Icons.logout_rounded),
                    label: Text(
                        auth.isGuest ? 'Leave offline workspace' : 'Sign out'),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Phone Master Pro - offline-first repair assistant. It never flashes, erases or bypasses locks from the phone.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestClaimCard extends ConsumerStatefulWidget {
  const _GuestClaimCard({required this.summary});
  final Map<String, int> summary;

  @override
  ConsumerState<_GuestClaimCard> createState() => _GuestClaimCardState();
}

class _GuestClaimCardState extends ConsumerState<_GuestClaimCard> {
  bool _busy = false;

  Future<void> _claim() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Import offline workspace data?',
      message:
          'All jobs, customers, history, device records and saved items from the offline guest workspace on this phone will be moved into this account and queued for sync. Nothing is deleted.',
      confirmLabel: 'Import into my account',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final moved =
          await ref.read(authControllerProvider.notifier).claimGuestData();
      refreshData(ref);
      if (mounted) {
        showAppSnack(context,
            'Imported $moved item(s) into your account. They will sync automatically.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showAppSnack(context, 'Import failed: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = <String>[];
    const labels = {
      'customers': 'customers',
      'repair_jobs': 'jobs',
      'repair_history': 'history entries',
      'device_connections': 'device records',
      'favorites': 'saved items',
      'downloads': 'download records',
      'audit_logs': 'audit entries',
      'diagnostic_sessions': 'diagnostic sessions',
    };
    widget.summary.forEach((table, count) {
      parts.add('$count ${labels[table] ?? table.replaceAll('_', ' ')}');
    });
    return AppCard(
      borderColor: toneColor(context, 'warning').withOpacity(0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                  icon: Icons.move_down_rounded,
                  color: toneColor(context, 'warning')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Offline workspace data found',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(parts.join(', '),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'This data was created while signed out on this phone. Import it into your account to keep it and sync it across your devices.',
            style:
                Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _claim,
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_upload_outlined, size: 18),
            label: Text(_busy ? 'Importing...' : 'Import into my account'),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------- sync center

class SyncCenterScreen extends ConsumerWidget {
  const SyncCenterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncStatusProvider);
    final auth = ref.watch(authControllerProvider);
    final settings = ref.watch(settingsControllerProvider);
    final theme = Theme.of(context);
    final controller = ref.read(syncControllerProvider.notifier);
    final canSync = auth.isOnline && settings.supabaseReady;

    return Scaffold(
      appBar: AppBar(title: const Text('Sync center')),
      body: RefreshIndicator(
        onRefresh: () async {
          await controller.refreshPending();
          refreshData(ref);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageBody(
              maxWidth: 860,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            IconBadge(
                              icon: sync.syncing
                                  ? Icons.sync_rounded
                                  : sync.pendingCount > 0
                                      ? Icons.cloud_upload_outlined
                                      : sync.online
                                          ? Icons.cloud_done_outlined
                                          : Icons.cloud_off_rounded,
                              color: toneColor(
                                  context,
                                  sync.syncing
                                      ? 'info'
                                      : (sync.pendingCount > 0
                                          ? 'warning'
                                          : (sync.online
                                              ? 'success'
                                              : 'neutral'))),
                              size: 48,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sync.syncing
                                        ? 'Syncing...'
                                        : sync.pendingCount > 0
                                            ? '${sync.pendingCount} change${sync.pendingCount == 1 ? '' : 's'} waiting'
                                            : 'Everything is up to date',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    sync.online
                                        ? 'Connection available'
                                        : 'No connection - working offline',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        InfoRow(
                            label: 'Account',
                            value: auth.isOnline
                                ? (auth.email ?? 'Signed in')
                                : 'Not signed in (offline guest)'),
                        InfoRow(
                            label: 'Server',
                            value: settings.supabaseReady
                                ? (settings.config.supabaseUrl ?? 'Configured')
                                : 'Not configured'),
                        InfoRow(
                            label: 'Last successful sync',
                            value: sync.lastSyncAt == null
                                ? 'Never synced'
                                : '${Fmt.dateTime(sync.lastSyncAt)} (${Fmt.relative(sync.lastSyncAt)})'),
                        InfoRow(
                            label: 'Pending local changes',
                            value: '${sync.pendingCount}'),
                        if (sync.lastSummary != null)
                          InfoRow(
                              label: 'Last result', value: sync.lastSummary!),
                        if (sync.lastError != null) ...[
                          const SizedBox(height: 8),
                          Callout(
                              tone: 'error',
                              icon: Icons.error_outline_rounded,
                              title: 'Last sync problem',
                              text: sync.lastError!),
                        ],
                        if (!canSync) ...[
                          const SizedBox(height: 10),
                          Callout(
                            tone: 'info',
                            icon: Icons.info_outline_rounded,
                            title: auth.isGuest
                                ? 'You are in the offline guest workspace'
                                : (settings.supabaseReady
                                    ? 'You are offline'
                                    : 'No Supabase project configured'),
                            text: auth.isGuest
                                ? 'Everything works offline on this phone. Sign in with a Supabase-backed account to sync jobs, customers and device records, and to import your guest data. Diagnostics sessions stay on the device only.'
                                : settings.supabaseReady
                                    ? 'Changes stay in the local queue and upload automatically when the connection returns.'
                                    : 'Add your Supabase project URL and anon key in Settings to enable sign-in and sync. Local data and the offline catalog keep working without it.',
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: sync.syncing || !canSync
                                    ? null
                                    : () => controller.syncNow(),
                                icon: sync.syncing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2))
                                    : const Icon(Icons.sync_rounded, size: 18),
                                label: Text(
                                    sync.syncing ? 'Syncing...' : 'Sync now'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: sync.syncing || !canSync
                                    ? null
                                    : () async {
                                        final ok = await showConfirmDialog(
                                          context,
                                          title: 'Run a full resync?',
                                          message:
                                              'Pulls every record from the server again instead of only changes since the last sync. Local edits that have not uploaded yet are kept and pushed. Use this after installing on a new phone or if the catalog looks out of date.',
                                          confirmLabel: 'Full resync',
                                        );
                                        if (ok) {
                                          await controller.syncNow(full: true);
                                        }
                                      },
                                icon: const Icon(Icons.cloud_download_outlined,
                                    size: 18),
                                label: const Text('Full resync'),
                              ),
                            ),
                          ],
                        ),
                        if (!canSync &&
                            (auth.isGuest || !settings.supabaseReady)) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (auth.isGuest)
                                TextButton.icon(
                                    onPressed: () => context.go(Routes.login),
                                    icon: const Icon(Icons.login_rounded,
                                        size: 18),
                                    label: const Text('Sign in')),
                              if (!settings.supabaseReady)
                                TextButton.icon(
                                    onPressed: () =>
                                        context.push(Routes.settings),
                                    icon: const Icon(Icons.dns_outlined,
                                        size: 18),
                                    label: const Text('Server settings')),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Callout(
                    tone: 'info',
                    icon: Icons.merge_type_rounded,
                    title: 'How sync behaves offline and online',
                    text:
                        'Every change is written to SQLite on this phone first and queued. When you are signed in and online the queue pushes in dependency order (customers before jobs before history), and newer server changes are pulled with last-write-wins on updated_at. A queued local edit is never overwritten by stale data, and the same change is never uploaded twice. Diagnostic sessions and app settings stay on this device.',
                  ),
                  const SectionHeader(
                      title: 'Activity log',
                      subtitle: 'Most recent sync attempts, newest first'),
                  if (sync.log.isEmpty)
                    AppCard(
                        child: Text('No sync attempts yet on this phone.',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant)))
                  else
                    for (final e in sync.log)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                                e.ok
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.error_outline_rounded,
                                size: 18,
                                color: toneColor(
                                    context, e.ok ? 'success' : 'error')),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.message,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              height: 1.4,
                                              fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(Fmt.dateTime(e.time),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                              fontSize: 11.5,
                                              color: theme.colorScheme
                                                  .onSurfaceVariant)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- settings

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final sync = ref.watch(syncStatusProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Appearance'),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Theme',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(
                          'Dark is tuned for bench work; light is easier in bright rooms; System follows the phone.',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4)),
                      const SizedBox(height: 12),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto_rounded,
                                  size: 18)),
                          ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_outlined, size: 18)),
                          ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_outlined, size: 18)),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (s) => ref
                            .read(settingsControllerProvider.notifier)
                            .setThemeMode(s.first),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(
                    title: 'Server & sync',
                    subtitle:
                        'Optional Supabase project for accounts, sync and shared catalog updates'),
                const ServerConfigCard(),
                const SizedBox(height: 10),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ActionTile(
                        icon: Icons.sync_rounded,
                        title: 'Sync center',
                        subtitle: sync.pendingCount == 0
                            ? 'No pending changes'
                            : '${sync.pendingCount} pending change(s)',
                        onTap: () => context.push(Routes.syncCenter),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                      const Divider(height: 1),
                      ActionTile(
                        icon: Icons.storage_outlined,
                        title: 'Data stored on this phone',
                        subtitle:
                            'Catalog, jobs, customers, diagnostics, history, queue',
                        onTap: () => _showStorageInfo(context, ref),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'How the server is used'),
                const Callout(
                  tone: 'info',
                  icon: Icons.shield_outlined,
                  title: 'Offline-first, server optional',
                  text:
                      'The complete catalog, guides, diagnostics and all workspace features work with no server. If you add a Supabase project, only your own rows are readable or writable by your account (row-level security); shared catalog edits need the admin role. The URL and anon key are kept in Android secure storage. Never paste the service_role key here.',
                ),
                const SizedBox(height: 8),
                const Callout(
                  tone: 'warning',
                  icon: Icons.lock_outline_rounded,
                  title: 'What stays on the device',
                  text:
                      'Diagnostic sessions, app settings and your sign-in session never leave the phone. Firmware records edited offline wait in the queue and upload after an administrator signs in.',
                ),
                const SectionHeader(title: 'Onboarding'),
                AppCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.restart_alt_rounded),
                    title: const Text('Show welcome screens again',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text(
                        'Replays the introduction the next time the app starts.'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      await ref
                          .read(settingsControllerProvider.notifier)
                          .replayOnboarding();
                      if (context.mounted) {
                        await context.push(Routes.onboarding);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showStorageInfo(BuildContext context, WidgetRef ref) async {
    try {
      final counts = await ref.read(catalogRepositoryProvider).counts();
      final pending = ref.read(syncControllerProvider).pendingCount;
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Data on this phone'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InfoRow(
                    label: 'Catalog',
                    value: 'bundled seed + synced updates (SQLite)'),
                InfoRow(label: 'Processors', value: '${counts.processors}'),
                InfoRow(label: 'Phone models', value: '${counts.devices}'),
                InfoRow(label: 'Firmware records', value: '${counts.firmware}'),
                InfoRow(label: 'Guides', value: '${counts.guides}'),
                InfoRow(label: 'Diagnostics', value: '${counts.procedures}'),
                InfoRow(label: 'Fault codes', value: '${counts.faultCodes}'),
                InfoRow(label: 'Workflows', value: '${counts.unlocking}'),
                InfoRow(label: 'Pending sync changes', value: '$pending'),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Close'))
          ],
        ),
      );
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, 'Could not read local data counts: $e',
            error: true);
      }
    }
  }
}
