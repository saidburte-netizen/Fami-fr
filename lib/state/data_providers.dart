import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/catalog_repository.dart';
import '../data/models/catalog_models.dart';
import '../data/models/workshop_models.dart';
import 'auth_controller.dart';
import 'core_providers.dart';
import 'sync_controller.dart';

/// Bumped after every local mutation so the query providers below re-run.
final refreshTickProvider = StateProvider<int>((ref) => 0);

/// Call after a write to SQLite. Refreshes queries, the pending counter and schedules an auto-sync.
void refreshData(WidgetRef ref) {
  ref.read(refreshTickProvider.notifier).state++;
  final sync = ref.read(syncControllerProvider.notifier);
  sync.refreshPending();
  sync.scheduleSync();
}

final _catalogRevisionProvider = Provider<int>((ref) {
  ref.watch(refreshTickProvider);
  ref.watch(syncControllerProvider.select((s) => s.lastSyncAt));
  return 0;
});

CatalogRepository _catalog(Ref ref) {
  ref.watch(_catalogRevisionProvider);
  return ref.watch(catalogRepositoryProvider);
}

final _workspaceIdProvider = Provider<String>((ref) =>
    ref.watch(authControllerProvider.select((s) => s.effectiveUserId)));

// --------------------------------------------------------------------------- catalog queries

final brandsProvider =
    FutureProvider<List<Brand>>((ref) => _catalog(ref).brands());

final processorsProvider =
    FutureProvider<List<Processor>>((ref) => _catalog(ref).processors());

final devicesProvider =
    FutureProvider<List<Device>>((ref) => _catalog(ref).devices());

final deviceProcessorsProvider = FutureProvider<List<DeviceProcessor>>(
    (ref) => _catalog(ref).deviceProcessors());

final firmwareListProvider =
    FutureProvider<List<Firmware>>((ref) => _catalog(ref).firmwareList());

final allFirmwareProvider = FutureProvider<List<Firmware>>(
    (ref) => _catalog(ref).firmwareList(includeDeleted: true));

final firmwareSourcesProvider = FutureProvider<List<FirmwareSource>>(
    (ref) => _catalog(ref).firmwareSources());

final driversProvider =
    FutureProvider<List<Driver>>((ref) => _catalog(ref).drivers());

final toolsProvider =
    FutureProvider<List<ServicingTool>>((ref) => _catalog(ref).tools());

final toolCompatibilityProvider = FutureProvider<List<ToolCompatibility>>(
    (ref) => _catalog(ref).toolCompatibility());

final diagnosticCategoriesProvider = FutureProvider<List<DiagnosticCategory>>(
    (ref) => _catalog(ref).diagnosticCategories());

final diagnosticProceduresProvider = FutureProvider<List<DiagnosticProcedure>>(
    (ref) => _catalog(ref).diagnosticProcedures());

final guidesProvider =
    FutureProvider<List<RepairGuide>>((ref) => _catalog(ref).guides());

final guideCategoriesProvider =
    FutureProvider<List<String>>((ref) => _catalog(ref).guideCategories());

final faultCodesProvider =
    FutureProvider<List<FaultCode>>((ref) => _catalog(ref).faultCodes());

final announcementsProvider = FutureProvider<List<Announcement>>(
    (ref) => _catalog(ref).activeAnnouncements());

final unlockingWorkflowsProvider = FutureProvider<List<UnlockingWorkflow>>(
    (ref) => _catalog(ref).unlockingWorkflows());

final catalogCountsProvider =
    FutureProvider<CatalogCounts>((ref) => _catalog(ref).counts());

final firmwareByIdProvider = FutureProvider.family<Firmware?, String>(
    (ref, id) => _catalog(ref).firmwareById(id));

final processorByIdProvider = FutureProvider.family<Processor?, String>(
    (ref, id) => _catalog(ref).processorById(id));

final deviceByIdProvider = FutureProvider.family<Device?, String>(
    (ref, id) => _catalog(ref).deviceById(id));

final processorsForDeviceProvider =
    FutureProvider.family<List<Processor>, String>(
        (ref, deviceId) => _catalog(ref).processorsForDevice(deviceId));

final devicesForProcessorProvider = FutureProvider.family<List<Device>, String>(
    (ref, processorId) => _catalog(ref).devicesForProcessor(processorId));

final guideBySlugProvider = FutureProvider.family<RepairGuide?, String>(
    (ref, slug) => _catalog(ref).guideBySlug(slug));

final stepsForGuideProvider = FutureProvider.family<List<GuideStep>, String>(
    (ref, guideId) => _catalog(ref).stepsForGuide(guideId));

final procedureBySlugProvider =
    FutureProvider.family<DiagnosticProcedure?, String>(
        (ref, slug) => _catalog(ref).procedureBySlug(slug));

// --------------------------------------------------------------------------- favorites

/// Favorite keys in the form `entityType|entityId`.
final favoriteKeysProvider = FutureProvider<Set<String>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  final favs = await ref.watch(workshopRepositoryProvider).favorites(userId);
  return favs.map((f) => '${f.entityType}|${f.entityId}').toSet();
});

/// Favorites with their title, resolved from the catalog.
class ResolvedFavorite {
  const ResolvedFavorite(
      {required this.favorite,
      required this.title,
      required this.subtitle,
      required this.route});
  final Favorite favorite;
  final String title;
  final String subtitle;
  final String? route;
}

final resolvedFavoritesProvider =
    FutureProvider<List<ResolvedFavorite>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  final repo = ref.watch(workshopRepositoryProvider);
  final catalog = ref.watch(catalogRepositoryProvider);
  final favs = await repo.favorites(userId);
  final out = <ResolvedFavorite>[];
  for (final f in favs) {
    String title = f.entityId;
    String subtitle = f.entityType;
    String? route;
    switch (f.entityType) {
      case 'guide':
        final g = await catalog.guideBySlug(f.entityId);
        if (g != null) {
          title = g.title;
          subtitle = 'Repair guide';
          route = '/library/guide/${g.slug}';
        }
        break;
      case 'processor':
        final p = await catalog.processorById(f.entityId);
        if (p != null) {
          title = p.marketingName;
          subtitle = 'Processor - ${p.vendorGroup}';
          route = '/devices/processor/${p.id}';
        }
        break;
      case 'device':
        final d = await catalog.deviceById(f.entityId);
        if (d != null) {
          title = '${d.brandName ?? ''} ${d.modelName}'.trim();
          subtitle = 'Phone${d.codename != null ? ' - ${d.codename}' : ''}';
          route = '/devices/model/${d.id}';
        }
        break;
      case 'firmware':
        final fw = await catalog.firmwareById(f.entityId);
        if (fw != null) {
          title = '${fw.brandName} ${fw.modelName}';
          subtitle = 'Firmware - ${fw.codename}';
          route = '/library/firmware/${fw.id}';
        }
        break;
      case 'driver':
        final d = await catalog.driverById(f.entityId);
        if (d != null) {
          title = d.name;
          subtitle = 'Driver - ${d.category}';
          route = '/library/drivers';
        }
        break;
      case 'diagnostic':
        final p = await catalog.procedureBySlug(f.entityId);
        if (p != null) {
          title = p.title;
          subtitle = 'Recovery assistant';
          route = '/recovery/${p.slug}';
        }
        break;
      case 'tool':
        final tools = await catalog.tools();
        final t = tools.where((e) => e.id == f.entityId).toList();
        if (t.isNotEmpty) {
          title = t.first.name;
          subtitle = 'Servicing tool';
          route = '/library/flashing';
        }
        break;
    }
    out.add(ResolvedFavorite(
        favorite: f, title: title, subtitle: subtitle, route: route));
  }
  return out;
});

// --------------------------------------------------------------------------- workshop queries

final customersProvider = FutureProvider<List<Customer>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).customers(userId);
});

final jobsProvider = FutureProvider<List<RepairJob>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).jobs(userId);
});

final jobCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).jobCountsByStatus(userId);
});

final recentHistoryProvider =
    FutureProvider<List<RepairHistoryEntry>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).recentHistory(userId);
});

final connectionsProvider = FutureProvider<List<DeviceConnection>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).connections(userId);
});

final downloadsProvider = FutureProvider<List<DownloadRecord>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).downloads(userId);
});

final diagnosticSessionsProvider =
    FutureProvider<List<DiagnosticSession>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).diagnosticSessions(userId);
});

final jobByIdProvider =
    FutureProvider.family<RepairJob?, String>((ref, id) async {
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).jobById(id);
});

final historyForJobProvider =
    FutureProvider.family<List<RepairHistoryEntry>, String>((ref, jobId) async {
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).historyForJob(jobId);
});

final customerByIdProvider =
    FutureProvider.family<Customer?, String>((ref, id) async {
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).customerById(id);
});

final diagnosticSessionByIdProvider =
    FutureProvider.family<DiagnosticSession?, String>((ref, id) async {
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).sessionById(id);
});

final guestDataSummaryProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).guestDataSummary();
});

final auditLogsProvider = FutureProvider<List<AuditLog>>((ref) async {
  final userId = ref.watch(_workspaceIdProvider);
  ref.watch(refreshTickProvider);
  return ref.watch(workshopRepositoryProvider).auditLogs(userId);
});
