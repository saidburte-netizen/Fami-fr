import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/formatters.dart';
import '../../core/validators.dart';
import '../../state/auth_controller.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _workshop;
  late final TextEditingController _phone;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authControllerProvider);
    _name = TextEditingController(text: auth.fullName ?? '');
    _workshop = TextEditingController(
        text: auth.workshopName ?? (auth.isGuest ? (auth.fullName ?? '') : ''));
    _phone = TextEditingController(text: auth.phone ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _workshop.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _optionalName(String? v, String field) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    return Validators.name(t, field);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final auth = ref.read(authControllerProvider);
    final error = await ref.read(authControllerProvider.notifier).updateProfile(
          fullName: auth.isGuest ? null : _name.text.trim(),
          workshopName: _workshop.text.trim(),
          phone: auth.isGuest ? null : _phone.text.trim(),
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (error == null) {
      refreshData(ref);
      showAppSnack(context,
          auth.isGuest ? 'Offline workspace name updated.' : 'Profile saved.');
    } else {
      showAppSnack(context, error, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final guestSummary = auth.isOnline
        ? (ref.watch(guestDataSummaryProvider).valueOrNull ??
            const <String, int>{})
        : const <String, int>{};
    final guestTotal = guestSummary.values.fold<int>(0, (a, b) => a + b);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        children: [
          PageBody(
            maxWidth: 680,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Row(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            theme.colorScheme.primary,
                            theme.colorScheme.secondary
                          ]),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(Fmt.initials(auth.displayName),
                            style: TextStyle(
                                color: theme.colorScheme.onPrimary,
                                fontSize: 22,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(auth.displayName,
                                style: theme.textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(
                              auth.isOnline
                                  ? (auth.email ?? 'Signed in')
                                  : 'Offline guest workspace',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (auth.isOnline)
                                  const Pill('Online account',
                                      tone: 'success',
                                      icon: Icons.cloud_done_outlined),
                                if (auth.isOnline && auth.isAdmin)
                                  const Pill('Administrator',
                                      tone: 'primary',
                                      icon:
                                          Icons.admin_panel_settings_outlined),
                                if (auth.isGuest)
                                  const Pill('Guest - data stays on this phone',
                                      tone: 'neutral',
                                      icon: Icons.phonelink_lock_outlined),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (auth.isGuest) ...[
                  const SizedBox(height: 12),
                  const Callout(
                    tone: 'info',
                    icon: Icons.phonelink_lock_outlined,
                    title: 'You are working in the offline guest workspace',
                    text:
                        'Everything you create is saved on this phone only. Sign in with an account to sync across devices and to import your guest data. Diagnostics sessions always stay device-only.',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                          child: FilledButton.icon(
                              onPressed: () => context.go(Routes.login),
                              icon: const Icon(Icons.login_rounded),
                              label: const Text('Sign in'))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: OutlinedButton.icon(
                              onPressed: () => context.go(Routes.register),
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: const Text('Create account'))),
                    ],
                  ),
                ],
                if (auth.isOnline && guestTotal > 0) ...[
                  const SizedBox(height: 12),
                  AppCard(
                    borderColor: toneColor(context, 'warning').withOpacity(0.5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Offline workspace data can be imported',
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          '$guestTotal item(s) created while signed out are waiting on this phone. Import them from the More tab so they belong to your account and sync.',
                          style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.45,
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await showConfirmDialog(
                              context,
                              title: 'Import offline workspace data?',
                              message:
                                  'All jobs, customers, history, device records and saved items from the offline guest workspace are moved into this account and queued for sync.',
                              confirmLabel: 'Import into my account',
                            );
                            if (!ok || !context.mounted) return;
                            final moved = await ref
                                .read(authControllerProvider.notifier)
                                .claimGuestData();
                            refreshData(ref);
                            if (context.mounted) {
                              showAppSnack(context,
                                  'Imported $moved item(s) into your account.');
                            }
                          },
                          icon: const Icon(Icons.move_down_rounded, size: 18),
                          label: const Text('Import guest data now'),
                        ),
                      ],
                    ),
                  ),
                ],
                SectionHeader(
                    title: auth.isGuest ? 'Workspace name' : 'Profile details'),
                Form(
                  key: _formKey,
                  child: AppCard(
                    child: Column(
                      children: [
                        if (!auth.isGuest) ...[
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                                labelText: 'Full name',
                                prefixIcon: Icon(Icons.badge_outlined)),
                            validator: (v) => _optionalName(v, 'Full name'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _workshop,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Workshop name',
                            hintText: 'e.g. Burte Mobile Care',
                            prefixIcon: Icon(Icons.storefront_outlined),
                          ),
                          validator: (v) => _optionalName(v, 'Workshop name'),
                        ),
                        if (!auth.isGuest) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                                labelText: 'Contact phone',
                                prefixIcon: Icon(Icons.call_outlined)),
                            validator: (v) => Validators.phone(v),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            initialValue: auth.email ?? '',
                            enabled: false,
                            decoration: const InputDecoration(
                                labelText: 'Sign-in email',
                                prefixIcon:
                                    Icon(Icons.alternate_email_rounded)),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          auth.isGuest
                              ? 'This name labels your offline workspace on this phone. It is not an account.'
                              : 'Your name and workshop appear on repair jobs and sync with your account through Supabase.',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving
                      ? 'Saving...'
                      : (auth.isGuest
                          ? 'Save workspace name'
                          : 'Save profile')),
                ),
                const SizedBox(height: 18),
                if (auth.isAuthed) ...[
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
                            : 'Local data stays on this phone. Anything not synced yet stays queued and uploads next time you sign in as the same account.',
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
                  const SizedBox(height: 20),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
