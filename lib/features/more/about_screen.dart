import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../state/data_providers.dart';
import '../../state/settings_controller.dart';
import '../../state/sync_controller.dart';
import '../../widgets/common.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(catalogCountsProvider).valueOrNull;
    final settings = ref.watch(settingsControllerProvider);
    final sync = ref.watch(syncStatusProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const Center(child: AppLogo(size: 76)),
                const SizedBox(height: 14),
                Text('Phone Master Pro',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                const SizedBox(height: 4),
                Text('Professional phone repair companion',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 10),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snap) {
                    final info = snap.data;
                    return Text(
                      info == null
                          ? 'Version information unavailable'
                          : 'Version ${info.version} (build ${info.buildNumber}) - ${info.packageName}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    );
                  },
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Built for repair benches',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                        'Phone Master Pro brings a verified phone and processor catalog, step-by-step repair guides, a guided diagnostic assistant, firmware and driver references, and an offline-first repair job workspace into one Android app. It works with no internet connection and syncs to your own Supabase project when you sign in.',
                        style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.55,
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Safety boundary'),
                const Callout(
                  tone: 'warning',
                  icon: Icons.gpp_maybe_outlined,
                  title: 'What this app does NOT do',
                  text:
                      'Phone Master Pro never flashes firmware, erases partitions, enters or commands EDL / BROM / download / DFU modes, bypasses FRP, carrier or screen locks, or automates account recovery. It does not download or host firmware files. Firmware restores and unlocking are documented as workstation / owner-authorised workflows with official sources.',
                ),
                const SizedBox(height: 8),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('What it does on the phone',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      const BulletList(
                        items: [
                          'Scans USB devices attached over USB-OTG and explains the USB mode each one exposes.',
                          'Performs a standard, read-only ADB handshake and "shell:getprop" probe to read model, build and SoC hints - only after Android grants USB and debugging permission.',
                          'Saves the probe result as a local device record you can attach to a repair job.',
                          'Runs the diagnostic decision tree with a hard safety checkpoint before any flashing advice.',
                        ],
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Offline catalog on this phone'),
                AppCard(
                  child: counts == null
                      ? const LoadingView(label: 'Counting local catalog...')
                      : Column(
                          children: [
                            InfoRow(
                                label: 'Processors',
                                value:
                                    '${counts.processors} across ${counts.brands} brands'),
                            InfoRow(
                                label: 'Phone models',
                                value: '${counts.devices}'),
                            InfoRow(
                                label: 'Firmware records',
                                value: '${counts.firmware}'),
                            InfoRow(
                                label: 'Repair guides',
                                value: '${counts.guides}'),
                            InfoRow(
                                label: 'Diagnostic procedures',
                                value: '${counts.procedures}'),
                            InfoRow(
                                label: 'Fault codes',
                                value: '${counts.faultCodes}'),
                            InfoRow(
                                label: 'Drivers', value: '${counts.drivers}'),
                            InfoRow(
                                label: 'Servicing tools (reference)',
                                value: '${counts.tools}'),
                            InfoRow(
                                label: 'Unlocking workflows',
                                value: '${counts.unlocking}'),
                          ],
                        ),
                ),
                const SectionHeader(title: 'Runtime status'),
                AppCard(
                  child: Column(
                    children: [
                      InfoRow(
                          label: 'Server',
                          value: settings.supabaseReady
                              ? 'Configured and initialised'
                              : (settings.config.isComplete
                                  ? 'Configured but not ready'
                                  : 'Not configured (offline mode)')),
                      InfoRow(
                          label: 'Connectivity',
                          value: sync.online ? 'Online' : 'Offline'),
                      InfoRow(
                          label: 'Pending changes',
                          value: '${sync.pendingCount}'),
                      InfoRow(
                          label: 'Last sync',
                          value: sync.lastSyncAt ?? 'Never'),
                    ],
                  ),
                ),
                const SectionHeader(title: 'Credits & licenses'),
                AppCard(
                  child: Text(
                    'Built with Flutter, Riverpod, GoRouter, Dio and Supabase. Catalog entries list their official manufacturer sources; servicing tools and drivers are compatibility references with links to official pages. Open-source package licenses are available in the standard Flutter license page.',
                    style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.5, color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton.icon(
                    onPressed: () => showLicensePage(
                        context: context,
                        applicationName: 'Phone Master Pro',
                        applicationVersion: 'Version information'),
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('Open-source licenses'),
                  ),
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
