import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../core/usb_protocol.dart';
import '../../data/models/workshop_models.dart';
import '../../platform/usb_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../state/devices_controller.dart';
import '../../widgets/common.dart';

/// Connected phones: enumerate USB devices, explain what each USB mode means and run a
/// read-only ADB `getprop` probe on the phone running the app. No flashing or unlocking happens here.
class ConnectedDevicesScreen extends ConsumerStatefulWidget {
  const ConnectedDevicesScreen({super.key});

  @override
  ConsumerState<ConnectedDevicesScreen> createState() =>
      _ConnectedDevicesScreenState();
}

class _ConnectedDevicesScreenState
    extends ConsumerState<ConnectedDevicesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = ref.read(connectedDevicesControllerProvider);
      if (!c.scanned && !c.scanning) {
        ref.read(connectedDevicesControllerProvider.notifier).scan();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(connectedDevicesControllerProvider);
    final controller = ref.read(connectedDevicesControllerProvider.notifier);
    final connections = ref.watch(connectionsProvider).valueOrNull ??
        const <DeviceConnection>[];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Connected phones'),
        actions: [
          IconButton(
            tooltip: 'Scan USB devices',
            onPressed: state.scanning ? null : controller.scan,
            icon: state.scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: controller.scan,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageBody(
              maxWidth: 960,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Callout(
                    tone: 'info',
                    icon: Icons.shield_outlined,
                    title: 'Read-only diagnostics',
                    text:
                        'Phone Master Pro inspects USB descriptors and, when you allow it, performs a standard ADB handshake to run the read-only "getprop" command. It never flashes, erases, unlocks, bypasses FRP or sends EDL / BROM / download-mode commands.',
                  ),
                  const SizedBox(height: 12),
                  if (state.systemInfo != null)
                    _ThisPhoneCard(info: state.systemInfo!),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: state.scanning ? null : controller.scan,
                    icon: state.scanning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.usb_rounded),
                    label: Text(state.scanning
                        ? 'Scanning USB...'
                        : 'Scan USB devices'),
                  ),
                  if (state.error != null) ...[
                    const SizedBox(height: 10),
                    Callout(
                        tone: 'error',
                        icon: Icons.error_outline_rounded,
                        title: 'USB scan / probe problem',
                        text: state.error!),
                  ],
                  if (state.notice != null) ...[
                    const SizedBox(height: 10),
                    Callout(
                        tone: 'success',
                        icon: Icons.check_circle_outline_rounded,
                        text: state.notice!),
                  ],
                  const SectionHeader(
                      title: 'USB devices on this phone\'s USB port',
                      subtitle:
                          'Use a USB-OTG adapter or cable; the other phone appears here'),
                  if (state.scanning && state.devices.isEmpty)
                    const AppCard(
                        child: LoadingView(label: 'Looking for USB devices...'))
                  else if (state.systemInfo != null &&
                      !state.systemInfo!.platformSupported)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('USB host access needs the Android app',
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            'This build is not running on Android (or the USB host feature is unavailable), so no USB devices can be listed. Install the Android APK on an OTG-capable phone to inspect a connected device.',
                            style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.45,
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  else if (state.devices.isEmpty)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconBadge(
                                  icon: Icons.usb_off_rounded,
                                  color: toneColor(context, 'neutral')),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Text('No USB device detected',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w800))),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Checklist:\n'
                            '- Use a USB-OTG adapter (or a USB-C cable that supports data) and a charged phone.\n'
                            '- Unlock the other phone and choose "File transfer" or "USB debugging" on its USB options notification.\n'
                            '- Some cables are charge-only; try a known-good data cable.\n'
                            '- After plugging in, tap Scan USB devices again.',
                            style: theme.textTheme.bodySmall?.copyWith(
                                height: 1.55,
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final d in state.devices) ...[
                      _UsbDeviceCard(
                        device: d,
                        busy: state.busyDeviceId != null,
                        busyThis: state.busyDeviceId == d.deviceId,
                        probe: state.probes[d.deviceId],
                        onGrant: () => controller.grantAccess(d.deviceId),
                        onProbe: () => controller.probe(d),
                      ),
                      const SizedBox(height: 10),
                    ],
                  const SizedBox(height: 8),
                  const _HowToCard(),
                  const SectionHeader(
                      title: 'Saved device records',
                      subtitle:
                          'Created when an ADB probe succeeds; synced with your account'),
                  if (connections.isEmpty)
                    AppCard(
                      child: Text(
                        'No device records yet. After a successful ADB probe, the model, build, Android version and SoC hints are saved here and can be attached to a repair job.',
                        style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.45,
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    )
                  else
                    for (final c in connections) ...[
                      _ConnectionCard(connection: c),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThisPhoneCard extends StatelessWidget {
  const _ThisPhoneCard({required this.info});
  final SystemInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                  icon: Icons.phone_android_rounded,
                  color: toneColor(
                      context, info.platformSupported ? 'success' : 'neutral')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('This phone (running Phone Master Pro)',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    Text('${info.manufacturer} ${info.model}',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
              Pill('Android ${info.androidVersion}', tone: 'info'),
            ],
          ),
          const SizedBox(height: 12),
          InfoRow(
              label: 'Brand / model', value: '${info.brand} / ${info.model}'),
          InfoRow(
              label: 'Android',
              value: '${info.androidVersion} (API ${info.sdkInt})'),
          InfoRow(label: 'Build ID', value: info.buildId),
          InfoRow(
              label: 'Supported ABIs',
              value: info.supportedAbis.isEmpty
                  ? '-'
                  : info.supportedAbis.join(', ')),
          InfoRow(label: 'Battery', value: info.batteryLabel),
          InfoRow(
              label: 'Internal storage',
              value:
                  '${Fmt.bytes(info.storageFreeBytes)} free of ${Fmt.bytes(info.storageTotalBytes)}'),
        ],
      ),
    );
  }
}

class _UsbDeviceCard extends StatelessWidget {
  const _UsbDeviceCard({
    required this.device,
    required this.busy,
    required this.busyThis,
    required this.probe,
    required this.onGrant,
    required this.onProbe,
  });

  final UsbDeviceInfo device;
  final bool busy;
  final bool busyThis;
  final AdbProbeResult? probe;
  final VoidCallback onGrant;
  final VoidCallback onProbe;

  String _toneForKind(String kind) {
    switch (kind) {
      case UsbConnectionKind.adb:
        return 'success';
      case UsbConnectionKind.fastboot:
        return 'warning';
      case UsbConnectionKind.edl:
      case UsbConnectionKind.mediatekBrom:
        return 'error';
      case UsbConnectionKind.mtp:
      case UsbConnectionKind.ptp:
      case UsbConnectionKind.massStorage:
      case UsbConnectionKind.rndis:
        return 'info';
      default:
        return 'neutral';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cls = device.classification;
    return AppCard(
      borderColor: cls.isRestrictedMode
          ? toneColor(context, 'error').withOpacity(0.5)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                  icon: Icons.usb_rounded,
                  color: toneColor(
                      context,
                      _toneForKind(
                          cls.kinds.isEmpty ? 'unknown' : cls.kinds.first))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.displayName,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      'VID ${Fmt.usbId(device.vendorId)} - PID ${Fmt.usbId(device.productId)} - device #${device.deviceId}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFamily: 'monospace'),
                    ),
                  ],
                ),
              ),
              Pill(
                  device.permissionGranted
                      ? 'Permission granted'
                      : 'No permission yet',
                  tone: device.permissionGranted ? 'success' : 'neutral',
                  icon: device.permissionGranted
                      ? Icons.lock_open_rounded
                      : Icons.lock_outline_rounded),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < cls.labels.length; i++)
                Pill(cls.labels[i], tone: _toneForKind(cls.kinds[i])),
              if (cls.labels.isEmpty)
                const Pill('Unrecognised USB device', tone: 'neutral'),
            ],
          ),
          if (device.interfaces.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Interfaces',
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            for (final i in device.interfaces)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '${_interfaceName(i)} - ${i.descriptor}',
                  style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
          ],
          const SizedBox(height: 10),
          Text(cls.guidance,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5)),
          if ((device.productName ?? '').isNotEmpty ||
              (device.manufacturerName ?? '').isNotEmpty ||
              (device.serial ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            InfoRow(
                label: 'Descriptors',
                value: [
                  device.manufacturerName,
                  device.productName,
                  if ((device.serial ?? '').isNotEmpty)
                    'serial ${device.serial}'
                ].whereType<String>().where((s) => s.isNotEmpty).join(' / ')),
          ],
          const SizedBox(height: 12),
          if (!cls.isRestrictedMode) ...[
            if (!device.permissionGranted)
              FilledButton.icon(
                onPressed: busy ? null : onGrant,
                icon: busyThis
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.lock_open_rounded),
                label: Text(busyThis
                    ? 'Waiting for Android permission prompt...'
                    : 'Grant USB access'),
              )
            else if (cls.canProbeAdb)
              FilledButton.icon(
                onPressed: busy ? null : onProbe,
                icon: busyThis
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.troubleshoot_rounded),
                label: Text(busyThis
                    ? 'Probing (accept the debugging prompt on the other phone)...'
                    : 'Probe with ADB (read-only getprop)'),
              )
            else
              OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.info_outline_rounded),
                label: const Text('ADB interface not exposed in this USB mode'),
              ),
          ] else
            Callout(
              tone: 'error',
              icon: Icons.gpp_bad_outlined,
              title: 'Service mode detected - not handled by this app',
              text:
                  'This device is in a low-level service mode (Qualcomm EDL 9008 or MediaTek BROM). It is not an ADB device. Phone Master Pro cannot flash or interact with it; follow the manufacturer or authorised service workflow on a workstation.',
            ),
          if (probe != null) ...[
            const SizedBox(height: 12),
            _ProbeResultView(
                probe: probe!,
                onFlashPlan: () => context.push(Routes.flashing)),
          ],
        ],
      ),
    );
  }
}

String _interfaceName(UsbInterfaceRef i) {
  if (i.isAdb) return 'ADB';
  if (i.isFastboot) return 'Fastboot';
  if (i.isMtp) return 'MTP';
  if (i.isPtp) return 'PTP';
  if (i.isMassStorage) return 'Mass storage';
  if (i.isRndis) return 'RNDIS';
  if (i.isCdc) return 'CDC';
  if (i.isVendorSpecific) return 'Vendor-specific';
  return 'Class ${i.interfaceClass}';
}

class _ProbeResultView extends StatelessWidget {
  const _ProbeResultView({required this.probe, required this.onFlashPlan});
  final AdbProbeResult probe;
  final VoidCallback onFlashPlan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!probe.ok) {
      return Callout(
        tone: 'error',
        icon: Icons.error_outline_rounded,
        title: 'ADB probe did not complete (stage: ${probe.stage})',
        text: probe.error ??
            'The ADB probe failed. Check the phone screen and try again.',
      );
    }
    final hints = deriveHardwareHints(probe.properties);
    final selectedKeys = <String>[
      'model',
      'brand',
      'manufacturer',
      'device',
      'product',
      'board',
      'platform',
      'androidVersion',
      'sdk',
      'buildId',
      'socManufacturer',
      'socModel',
      'boardPlatform',
      'hardware',
    ].where((k) => (hints[k] ?? '').trim().isNotEmpty).toList();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: toneColor(context, 'success').withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border:
            Border.all(color: toneColor(context, 'success').withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_outline_rounded,
                  size: 18, color: toneColor(context, 'success')),
              const SizedBox(width: 8),
              Expanded(
                  child: Text('ADB probe succeeded',
                      style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: toneColor(context, 'success')))),
              if (probe.connectionType != null)
                Pill('adb ${probe.connectionType}', tone: 'success'),
            ],
          ),
          const SizedBox(height: 8),
          for (final k in selectedKeys) InfoRow(label: k, value: hints[k]!),
          const SizedBox(height: 6),
          Text(
            'Hardware hints are derived from build properties reported by the phone. Treat them as hints, not proof of the exact SoC variant.',
            style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onFlashPlan,
            icon: const Icon(Icons.desktop_windows_rounded, size: 18),
            label: const Text('Open workstation flashing workflow'),
          ),
        ],
      ),
    );
  }
}

class _HowToCard extends StatelessWidget {
  const _HowToCard();

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        leading: const Icon(Icons.help_outline_rounded),
        title: const Text('How to prepare a phone for ADB probing',
            style: TextStyle(fontWeight: FontWeight.w700)),
        children: const [
          BulletList(
            numbered: true,
            items: [
              'On the phone to be inspected, open Settings > About phone and tap "Build number" seven times to enable Developer options.',
              'Open Developer options and turn on "USB debugging".',
              'Connect the phone to this phone with a USB-OTG adapter or data cable and unlock its screen.',
              'On this phone, tap "Grant USB access" and accept Android\'s USB permission prompt.',
              'On the other phone, accept the "Allow USB debugging?" RSA prompt (tick "Always allow"), then tap "Probe with ADB".',
            ],
          ),
          SizedBox(height: 6),
          Callout(
            tone: 'info',
            text:
                'The probe only asks for a shell running "getprop". If the other phone is locked or debugging is not authorised, ADB returns "unauthorized" and the probe reports that stage without changing anything.',
          ),
        ],
      ),
    );
  }
}

class _ConnectionCard extends ConsumerStatefulWidget {
  const _ConnectionCard({required this.connection});
  final DeviceConnection connection;

  @override
  ConsumerState<_ConnectionCard> createState() => _ConnectionCardState();
}

class _ConnectionCardState extends ConsumerState<_ConnectionCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.connection;
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconBadge(
                  icon: Icons.smartphone_rounded,
                  color: Color(0xFF34D399),
                  size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.deviceLabel,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if ((c.androidVersion ?? '').isNotEmpty)
                          'Android ${c.androidVersion}',
                        if ((c.buildNumber ?? '').isNotEmpty) c.buildNumber!,
                        if ((c.processor ?? '').isNotEmpty) c.processor!,
                        Fmt.relative(c.connectedAt)
                      ].join(' - '),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete device record',
                onPressed: () async {
                  final ok = await showConfirmDialog(context,
                      title: 'Delete device record?',
                      message:
                          'The saved record for ${c.deviceLabel} is removed from this phone and from your account on the next sync.',
                      confirmLabel: 'Delete',
                      destructive: true);
                  if (!ok) return;
                  await ref.read(workshopRepositoryProvider).deleteConnection(
                      c.id, ref.read(authControllerProvider).effectiveUserId);
                  refreshData(ref);
                  if (context.mounted) {
                    showAppSnack(context, 'Device record deleted.');
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          if (c.connectionTypes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in c.connectionTypes) Pill(t, tone: 'info')
              ],
            ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(
                  _expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18),
              label: Text(_expanded ? 'Hide details' : 'Show details'),
            ),
          ),
          if (_expanded) ...[
            InfoRow(
                label: 'Vendor / product',
                value: '${c.vendor ?? '-'} / ${c.product ?? '-'}'),
            InfoRow(label: 'Manufacturer', value: c.manufacturer ?? '-'),
            InfoRow(label: 'Model', value: c.model ?? '-'),
            InfoRow(label: 'Codename', value: c.codename ?? '-'),
            InfoRow(label: 'Build number', value: c.buildNumber ?? '-'),
            InfoRow(label: 'Processor hints', value: c.processor ?? '-'),
            InfoRow(label: 'Connected', value: Fmt.dateTime(c.connectedAt)),
            if (c.properties.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Build properties captured',
                  style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              for (final e in c.properties.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: SelectableText('${e.key} = ${e.value}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.push(Routes.jobEditFor(
                  device: c.deviceLabel,
                  brand: c.manufacturer,
                  model: c.model)),
              icon: const Icon(Icons.assignment_add, size: 18),
              label: const Text('Create repair job from this device'),
            ),
          ],
        ],
      ),
    );
  }
}
