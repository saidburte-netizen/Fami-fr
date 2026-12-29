import 'package:flutter/material.dart';

import 'common.dart';

/// The documented, honest workstation workflow for any firmware/flashing task.
/// Phone Master Pro never flashes, erases or unlocks from the phone itself.
const List<String> kWorkstationSteps = [
  'Back up the customer\'s data if the phone still boots, or record that it cannot be accessed. Get written consent for possible data loss before any erasing step.',
  'Confirm the exact model number, codename and current build (Settings > About phone, the box/label, or the in-app ADB probe) - never guess from the marketing name.',
  'Download firmware only from the official source listed for that exact model/codename (or the vendor\'s authorised service portal). Verify the published checksum or signature when available.',
  'Prepare a workstation with the official tools and drivers: Android SDK Platform Tools and the vendor\'s official flash utility or authorised service tool.',
  'Charge the phone to at least 50%, use a known-good data cable and a reliable USB port, and close other phone tools that may claim the device.',
  'Follow the official flashing instructions for that model. A locked bootloader, FRP or carrier lock is never bypassed - use the owner\'s official unlock or account-recovery route.',
  'After flashing, verify boot and key functions (calls, Wi-Fi, camera, charging, sensors), then record the outcome and firmware version in the repair job history.',
];

/// Card explaining that flashing is a workstation workflow and how to run it.
class WorkstationWorkflowCard extends StatelessWidget {
  const WorkstationWorkflowCard(
      {super.key,
      this.title = 'Workstation flashing workflow',
      this.firmwareHint});

  final String title;
  final String? firmwareHint;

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
                  icon: Icons.desktop_windows_rounded,
                  color: toneColor(context, 'warning')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('Performed by a technician on a PC - not by this app',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Callout(
            tone: 'warning',
            icon: Icons.gpp_maybe_outlined,
            title: 'Nothing is flashed from this phone',
            text:
                'Phone Master Pro does not send flash, erase, unlock, EDL, BROM or download-mode commands, does not download firmware files and does not bundle proprietary service tools. It plans and documents the job so you can carry it out safely on the workstation.',
          ),
          if ((firmwareHint ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Callout(
                tone: 'info',
                icon: Icons.system_update_alt_rounded,
                title: 'Firmware reference',
                text: firmwareHint!.trim()),
          ],
          const SizedBox(height: 14),
          Text('Workstation procedure',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const BulletList(
              items: kWorkstationSteps,
              numbered: true,
              icon: Icons.check_circle_outline_rounded),
        ],
      ),
    );
  }
}
