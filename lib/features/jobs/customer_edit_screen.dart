import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ids.dart';
import '../../core/validators.dart';
import '../../data/models/common.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class CustomerEditScreen extends ConsumerStatefulWidget {
  const CustomerEditScreen({super.key, this.customerId});

  final String? customerId;

  @override
  ConsumerState<CustomerEditScreen> createState() => _CustomerEditScreenState();
}

class _CustomerEditScreenState extends ConsumerState<CustomerEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();

  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _createdAt;

  bool get _isEdit => widget.customerId != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = await ref
          .read(workshopRepositoryProvider)
          .customerById(widget.customerId!);
      if (!mounted) return;
      if (c == null) {
        setState(() {
          _loading = false;
          _error = 'This customer no longer exists on this phone.';
        });
        return;
      }
      _createdAt = c.createdAt;
      _name.text = c.name;
      _phone.text = c.phone ?? '';
      _email.text = c.email ?? '';
      _address.text = c.address ?? '';
      _notes.text = c.notes ?? '';
      setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load customer: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _orNull(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final auth = ref.read(authControllerProvider);
      final repo = ref.read(workshopRepositoryProvider);
      final now = nowIso();
      final id = widget.customerId ?? newId();
      final customer = Customer(
        id: id,
        userId: auth.effectiveUserId,
        name: _name.text.trim(),
        phone: _orNull(_phone),
        email: _orNull(_email),
        address: _orNull(_address),
        notes: _orNull(_notes),
        createdAt: _isEdit ? (_createdAt ?? now) : now,
        updatedAt: now,
        dirty: true,
      );
      await repo.saveCustomer(customer);
      await repo.addAudit(
          auth.effectiveUserId, _isEdit ? 'customer.update' : 'customer.create',
          entityType: 'customer',
          entityId: id,
          details: {'name': customer.name});
      refreshData(ref);
      if (!mounted) return;
      showAppSnack(context, _isEdit ? 'Customer updated.' : 'Customer added.');
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, 'Could not save customer: $e', error: true);
      }
    }
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete customer?',
      message:
          '${_name.text.trim()} will be removed from your customer list. Repair jobs linked to this customer are kept and become walk-in jobs. The delete syncs to your account.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(workshopRepositoryProvider);
    await repo.deleteCustomer(widget.customerId!, auth.effectiveUserId);
    refreshData(ref);
    if (!mounted) return;
    showAppSnack(
        context, 'Customer deleted. Linked jobs are now walk-in jobs.');
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit customer' : 'New customer'),
        actions: [
          if (_isEdit && !_loading && _error == null)
            IconButton(
                tooltip: 'Delete customer',
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null
              ? ErrorView(message: _error!, onRetry: _load)
              : ListView(
                  children: [
                    PageBody(
                      maxWidth: 680,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionHeader(title: 'Customer details'),
                            AppCard(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: _name,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: const InputDecoration(
                                        labelText: 'Full name *',
                                        prefixIcon:
                                            Icon(Icons.person_outline_rounded)),
                                    validator: (v) =>
                                        Validators.name(v, 'Customer name'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _phone,
                                    keyboardType: TextInputType.phone,
                                    decoration: const InputDecoration(
                                        labelText: 'Phone',
                                        prefixIcon: Icon(Icons.call_outlined)),
                                    validator: (v) => Validators.phone(v),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _email,
                                    keyboardType: TextInputType.emailAddress,
                                    autocorrect: false,
                                    decoration: const InputDecoration(
                                        labelText: 'Email',
                                        prefixIcon: Icon(
                                            Icons.alternate_email_rounded)),
                                    validator: (v) =>
                                        Validators.email(v, required: false),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _address,
                                    maxLines: 2,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                        labelText: 'Address',
                                        prefixIcon:
                                            Icon(Icons.location_on_outlined)),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _notes,
                                    maxLines: 3,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                        labelText: 'Notes',
                                        hintText:
                                            'Preferred contact time, consent notes...'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Callout(
                              tone: 'info',
                              icon: Icons.privacy_tip_outlined,
                              text:
                                  'Collect only the contact details you need for the repair. Customer records live on this phone and, when you sync, in your own Supabase project protected by row-level security.',
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: _saving ? null : _save,
                              icon: _saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.save_outlined),
                              label: Text(_saving
                                  ? 'Saving...'
                                  : (_isEdit
                                      ? 'Save changes'
                                      : 'Add customer')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
