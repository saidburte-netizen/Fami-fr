import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/ids.dart';
import '../../core/validators.dart';
import '../../data/models/common.dart';
import '../../data/models/workshop_models.dart';
import '../../state/auth_controller.dart';
import '../../state/core_providers.dart';
import '../../state/data_providers.dart';
import '../../widgets/common.dart';

class JobEditScreen extends ConsumerStatefulWidget {
  const JobEditScreen({
    super.key,
    this.jobId,
    this.customerId,
    this.prefillDevice,
    this.prefillBrand,
    this.prefillModel,
    this.prefillIssue,
    this.prefillDiagnosis,
  });

  final String? jobId;
  final String? customerId;
  final String? prefillDevice;
  final String? prefillBrand;
  final String? prefillModel;
  final String? prefillIssue;
  final String? prefillDiagnosis;

  @override
  ConsumerState<JobEditScreen> createState() => _JobEditScreenState();
}

class _JobEditScreenState extends ConsumerState<JobEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _device = TextEditingController();
  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _imeiTail = TextEditingController();
  final _issue = TextEditingController();
  final _diagnosis = TextEditingController();
  final _notes = TextEditingController();
  final _cost = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _existingId;
  String? _createdAt;
  String? _customerId;
  String _status = 'intake';
  String _priority = 'normal';

  bool get _isEdit => widget.jobId != null;

  @override
  void initState() {
    super.initState();
    _customerId = widget.customerId;
    _device.text = widget.prefillDevice ?? '';
    _brand.text = widget.prefillBrand ?? '';
    _model.text = widget.prefillModel ?? '';
    _issue.text = widget.prefillIssue ?? '';
    _diagnosis.text = widget.prefillDiagnosis ?? '';
    _load();
  }

  Future<void> _load() async {
    if (widget.jobId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final job =
          await ref.read(workshopRepositoryProvider).jobById(widget.jobId!);
      if (!mounted) return;
      if (job == null) {
        setState(() {
          _loading = false;
          _loadError = 'This repair job no longer exists on this phone.';
        });
        return;
      }
      _existingId = job.id;
      _createdAt = job.createdAt;
      _customerId = job.customerId ?? _customerId;
      _status = job.status;
      _priority = job.priority;
      _device.text = job.deviceLabel;
      _brand.text = job.brand ?? '';
      _model.text = job.model ?? '';
      _imeiTail.text = job.imeiTail ?? '';
      _issue.text = job.reportedIssue ?? '';
      _diagnosis.text = job.diagnosis ?? '';
      _notes.text = job.technicianNotes ?? '';
      _cost.text = job.estimatedCost == null
          ? ''
          : job.estimatedCost!.toStringAsFixed(2);
      setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load the job: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _device.dispose();
    _brand.dispose();
    _model.dispose();
    _imeiTail.dispose();
    _issue.dispose();
    _diagnosis.dispose();
    _notes.dispose();
    _cost.dispose();
    super.dispose();
  }

  String? _trimOrNull(TextEditingController c) {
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
      final id = _existingId ?? newId();
      final now = nowIso();
      final costText = _cost.text.trim();
      final cost = costText.isEmpty
          ? null
          : double.tryParse(costText.replaceAll(',', '.'));
      final job = RepairJob(
        id: id,
        userId: auth.effectiveUserId,
        customerId: _customerId,
        deviceLabel: _device.text.trim(),
        brand: _trimOrNull(_brand),
        model: _trimOrNull(_model),
        imeiTail: _trimOrNull(_imeiTail),
        reportedIssue: _trimOrNull(_issue),
        diagnosis: _trimOrNull(_diagnosis),
        status: _status,
        priority: _priority,
        technicianNotes: _trimOrNull(_notes),
        estimatedCost: cost,
        createdAt: _isEdit ? (_createdAt ?? now) : now,
        updatedAt: now,
        dirty: true,
      );
      await repo.saveJob(job);
      await repo.addHistory(
        auth.effectiveUserId,
        id,
        _isEdit ? 'Job updated' : 'Job created',
        '${job.deviceLabel} - ${jobStatusLabel(job.status)}'
        '${_isEdit ? ' (edits saved)' : ''}',
      );
      refreshData(ref);
      if (!mounted) return;
      showAppSnack(context, _isEdit ? 'Job saved.' : 'Repair job created.');
      if (_isEdit) {
        context.pop();
      } else {
        context.pushReplacement(Routes.jobDetail(id));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, 'Could not save the job: $e', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers =
        ref.watch(customersProvider).valueOrNull ?? const <Customer>[];
    final selectedCustomer =
        customers.any((c) => c.id == _customerId) ? _customerId : null;
    return Scaffold(
      appBar:
          AppBar(title: Text(_isEdit ? 'Edit repair job' : 'New repair job')),
      body: _loading
          ? const LoadingView()
          : _loadError != null
              ? ErrorView(message: _loadError!, onRetry: _load)
              : ListView(
                  children: [
                    PageBody(
                      maxWidth: 760,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionHeader(title: 'Device & customer'),
                            AppCard(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: _device,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: const InputDecoration(
                                        labelText: 'Device label *',
                                        hintText: 'e.g. Samsung Galaxy A52s 5G',
                                        prefixIcon:
                                            Icon(Icons.smartphone_rounded)),
                                    validator: (v) =>
                                        Validators.required(v, 'Device label'),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller: _brand,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          decoration: const InputDecoration(
                                              labelText: 'Brand'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _model,
                                          decoration: const InputDecoration(
                                              labelText: 'Model number'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _imeiTail,
                                    keyboardType: TextInputType.number,
                                    maxLength: 4,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'Last 4 digits of IMEI / serial',
                                        counterText: '',
                                        prefixIcon: Icon(Icons.tag_rounded)),
                                    validator: (v) => Validators.imeiTail(v),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<String?>(
                                    value: selectedCustomer,
                                    decoration: const InputDecoration(
                                        labelText: 'Customer',
                                        prefixIcon:
                                            Icon(Icons.person_outline_rounded)),
                                    items: [
                                      const DropdownMenuItem<String?>(
                                          value: null,
                                          child: Text('Walk-in / no customer')),
                                      for (final c in customers)
                                        DropdownMenuItem<String?>(
                                            value: c.id,
                                            child: Text(c.name,
                                                overflow:
                                                    TextOverflow.ellipsis)),
                                    ],
                                    onChanged: (v) =>
                                        setState(() => _customerId = v),
                                  ),
                                  if (customers.isEmpty)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 6),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                            'No customers yet. Save the job first, then add a customer from the Customers tab.',
                                            style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SectionHeader(title: 'Reported problem'),
                            AppCard(
                              child: Column(
                                children: [
                                  TextFormField(
                                    controller: _issue,
                                    minLines: 2,
                                    maxLines: 4,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                        labelText: 'Reported issue',
                                        hintText:
                                            'What the customer says is wrong'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _diagnosis,
                                    minLines: 2,
                                    maxLines: 4,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                        labelText: 'Diagnosis',
                                        hintText: 'Findings from diagnostics'),
                                  ),
                                ],
                              ),
                            ),
                            const SectionHeader(title: 'Bench status'),
                            AppCard(
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: DropdownButtonFormField<String>(
                                          value: _status,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                              labelText: 'Status'),
                                          items: [
                                            for (final s in kJobStatuses)
                                              DropdownMenuItem(
                                                  value: s.value,
                                                  child: Text(s.label,
                                                      overflow: TextOverflow
                                                          .ellipsis))
                                          ],
                                          onChanged: (v) => setState(
                                              () => _status = v ?? _status),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: DropdownButtonFormField<String>(
                                          value: _priority,
                                          isExpanded: true,
                                          decoration: const InputDecoration(
                                              labelText: 'Priority'),
                                          items: [
                                            for (final p in kJobPriorities)
                                              DropdownMenuItem(
                                                  value: p.value,
                                                  child: Text(p.label,
                                                      overflow: TextOverflow
                                                          .ellipsis))
                                          ],
                                          onChanged: (v) => setState(
                                              () => _priority = v ?? _priority),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _cost,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: const InputDecoration(
                                        labelText: 'Estimated cost',
                                        hintText: '0.00',
                                        prefixText: '\$ ',
                                        prefixIcon:
                                            Icon(Icons.payments_outlined)),
                                    validator: (v) => Validators.money(v),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _notes,
                                    minLines: 2,
                                    maxLines: 5,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                        labelText: 'Technician notes',
                                        hintText:
                                            'Parts ordered, customer preferences, access codes handled securely...'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Callout(
                              tone: 'info',
                              icon: Icons.lock_outline_rounded,
                              text:
                                  'This job is saved on the phone first. If you are signed in and online it syncs automatically; otherwise it waits in the sync queue.',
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
                                  : (_isEdit ? 'Save changes' : 'Create job')),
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
