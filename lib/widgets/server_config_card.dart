import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/validators.dart';
import '../state/core_providers.dart';
import '../state/data_providers.dart';
import '../state/settings_controller.dart';
import 'common.dart';

/// Form to enter, test and save the Supabase project URL + anon key.
/// Used on the login screen and in Settings > Server & sync.
class ServerConfigCard extends ConsumerStatefulWidget {
  const ServerConfigCard({super.key, this.onSaved});

  final VoidCallback? onSaved;

  @override
  ConsumerState<ServerConfigCard> createState() => _ServerConfigCardState();
}

class _ServerConfigCardState extends ConsumerState<ServerConfigCard> {
  final _formKey = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _key = TextEditingController();
  late bool _prefilled = false;
  bool _obscure = true;
  bool _testing = false;
  bool _saving = false;
  String? _testMessage;
  bool _testOk = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider);
    if (!_prefilled) {
      _prefilled = true;
      _url.text = settings.config.supabaseUrl ?? '';
      _key.text = settings.config.supabaseAnonKey ?? '';
    }
    final theme = Theme.of(context);
    final hasConfig = settings.config.isComplete;
    return AppCard(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                    icon: Icons.cloud_outlined,
                    color: toneColor(context,
                        settings.supabaseReady ? 'success' : 'neutral')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Supabase server',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(
                        settings.supabaseReady
                            ? 'Configured. The SDK is initialised and ready for sign-in and sync.'
                            : 'Optional. The app works fully offline without a server; sync needs a project.',
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Pill(
                    settings.supabaseReady
                        ? 'Ready'
                        : (hasConfig ? 'Not ready' : 'Offline mode'),
                    tone: settings.supabaseReady
                        ? 'success'
                        : (hasConfig ? 'warning' : 'neutral')),
              ],
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Project URL',
                  hintText: 'https://your-project.supabase.co'),
              validator: (v) => Validators.supabaseUrl(v),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _key,
              obscureText: _obscure,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Anon (publishable) key',
                hintText: 'eyJhbGciOi...',
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show key' : 'Hide key',
                  icon: Icon(_obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              validator: (v) => Validators.required(v, 'Anon key'),
            ),
            const SizedBox(height: 8),
            Text(
              'Use only the anon (publishable) key here. Never paste the service_role / secret key into the app. The key is stored in the Android Keystore-backed secure storage.',
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, height: 1.4),
            ),
            if (_testMessage != null) ...[
              const SizedBox(height: 12),
              Callout(
                text: _testMessage!,
                tone: _testOk ? 'success' : 'error',
                title: _testOk
                    ? 'Connection test passed'
                    : 'Connection test failed',
                icon: _testOk
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _testing || _saving ? null : _test,
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.wifi_tethering_rounded, size: 18),
                    label: const Text('Test connection'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _testing || _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.link_rounded, size: 18),
                    label: const Text('Save & connect'),
                  ),
                ),
              ],
            ),
            if (hasConfig) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving || _testing ? null : _remove,
                  icon: const Icon(Icons.link_off_rounded, size: 18),
                  label: const Text('Disconnect & remove server settings'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _validate() {
    final ok = _formKey.currentState?.validate() ?? false;
    if (!ok) return false;
    final urlError = Validators.supabaseUrl(_url.text);
    if (urlError != null) return false;
    if (!_url.text.trim().startsWith('https://')) {
      setState(() {
        _testOk = false;
        _testMessage =
            'Use the https:// project URL from Supabase project settings.';
      });
      return false;
    }
    return true;
  }

  Future<void> _test() async {
    if (!_validate()) return;
    setState(() {
      _testing = true;
      _testMessage = null;
    });
    final error = await ref
        .read(settingsControllerProvider.notifier)
        .testConnection(_url.text, _key.text);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = error == null;
      _testMessage = error ??
          'Reached the project and could read the catalog table. You can save and connect.';
    });
  }

  Future<void> _save() async {
    if (!_validate()) return;
    setState(() {
      _saving = true;
      _testMessage = null;
    });
    final error = await ref
        .read(settingsControllerProvider.notifier)
        .saveServerConfig(_url.text, _key.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _testOk = error == null;
      _testMessage =
          error ?? 'Server saved. You can now sign in or create an account.';
    });
    ref.read(gatewayRevisionProvider.notifier).state++;
    if (error == null) {
      refreshData(ref);
      widget.onSaved?.call();
    }
  }

  Future<void> _remove() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Disconnect server?',
      message:
          'The stored URL and key are removed from this phone and any online session is signed out. Local data stays on the device.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _saving = true);
    await ref.read(settingsControllerProvider.notifier).clearServerConfig();
    ref.read(gatewayRevisionProvider.notifier).state++;
    if (!mounted) return;
    setState(() {
      _saving = false;
      _url.clear();
      _key.clear();
      _testMessage = null;
    });
    refreshData(ref);
    showAppSnack(
        context, 'Server settings removed. Offline mode remains available.');
  }
}
