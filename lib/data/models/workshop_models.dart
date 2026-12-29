import 'common.dart';

/// Local-only user id used while the app runs in the offline guest workspace.
const String kGuestUserId = 'local-guest';

class StatusOption {
  const StatusOption(this.value, this.label);
  final String value;
  final String label;
}

const List<StatusOption> kJobStatuses = [
  StatusOption('intake', 'Intake'),
  StatusOption('diagnosing', 'Diagnosing'),
  StatusOption('awaiting_parts', 'Awaiting parts'),
  StatusOption('in_repair', 'In repair'),
  StatusOption('testing', 'Testing'),
  StatusOption('ready', 'Ready for pickup'),
  StatusOption('delivered', 'Delivered'),
  StatusOption('cancelled', 'Cancelled'),
];

const List<StatusOption> kJobPriorities = [
  StatusOption('low', 'Low'),
  StatusOption('normal', 'Normal'),
  StatusOption('high', 'High'),
  StatusOption('urgent', 'Urgent'),
];

String jobStatusLabel(String v) => kJobStatuses
    .firstWhere((e) => e.value == v, orElse: () => StatusOption(v, v))
    .label;

String jobPriorityLabel(String v) => kJobPriorities
    .firstWhere((e) => e.value == v, orElse: () => StatusOption(v, v))
    .label;

const List<String> kFavoriteEntityTypes = [
  'guide',
  'processor',
  'device',
  'firmware',
  'driver',
  'diagnostic',
  'tool',
];

class Customer {
  const Customer({
    required this.id,
    required this.userId,
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String name;
  final String? phone;
  final String? email;
  final String? address;
  final String? notes;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final bool dirty;

  bool get isDeleted => deletedAt != null;

  factory Customer.fromMap(Map<String, dynamic> m) => Customer(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        name: asString(m['name']),
        phone: asStringOrNull(m['phone']),
        email: asStringOrNull(m['email']),
        address: asStringOrNull(m['address']),
        notes: asStringOrNull(m['notes']),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        deletedAt: asStringOrNull(m['deleted_at']),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'name': name,
        'phone': phone,
        'email': email,
        'address': address,
        'notes': notes,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }

  Customer copyWith({
    String? name,
    String? phone,
    String? email,
    String? address,
    String? notes,
    String? updatedAt,
    String? deletedAt,
    bool? dirty,
  }) =>
      Customer(
        id: id,
        userId: userId,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        address: address ?? this.address,
        notes: notes ?? this.notes,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
        dirty: dirty ?? this.dirty,
      );
}

class RepairJob {
  const RepairJob({
    required this.id,
    required this.userId,
    this.customerId,
    required this.deviceLabel,
    this.brand,
    this.model,
    this.imeiTail,
    this.reportedIssue,
    this.diagnosis,
    this.status = 'intake',
    this.priority = 'normal',
    this.technicianNotes,
    this.estimatedCost,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String? customerId;
  final String deviceLabel;
  final String? brand;
  final String? model;
  final String? imeiTail;
  final String? reportedIssue;
  final String? diagnosis;
  final String status;
  final String priority;
  final String? technicianNotes;
  final double? estimatedCost;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final bool dirty;

  bool get isDeleted => deletedAt != null;

  factory RepairJob.fromMap(Map<String, dynamic> m) => RepairJob(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        customerId: asStringOrNull(m['customer_id']),
        deviceLabel: asString(m['device_label']),
        brand: asStringOrNull(m['brand']),
        model: asStringOrNull(m['model']),
        imeiTail: asStringOrNull(m['imei_tail']),
        reportedIssue: asStringOrNull(m['reported_issue']),
        diagnosis: asStringOrNull(m['diagnosis']),
        status: asString(m['status'], 'intake'),
        priority: asString(m['priority'], 'normal'),
        technicianNotes: asStringOrNull(m['technician_notes']),
        estimatedCost: asDoubleOrNull(m['estimated_cost']),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        deletedAt: asStringOrNull(m['deleted_at']),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'customer_id': customerId,
        'device_label': deviceLabel,
        'brand': brand,
        'model': model,
        'imei_tail': imeiTail,
        'reported_issue': reportedIssue,
        'diagnosis': diagnosis,
        'status': status,
        'priority': priority,
        'technician_notes': technicianNotes,
        'estimated_cost': estimatedCost,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }

  RepairJob copyWith({
    String? customerId,
    bool clearCustomerId = false,
    String? deviceLabel,
    String? brand,
    String? model,
    String? imeiTail,
    String? reportedIssue,
    String? diagnosis,
    String? status,
    String? priority,
    String? technicianNotes,
    double? estimatedCost,
    bool clearEstimatedCost = false,
    String? updatedAt,
    String? deletedAt,
    bool? dirty,
  }) =>
      RepairJob(
        id: id,
        userId: userId,
        customerId: clearCustomerId ? null : (customerId ?? this.customerId),
        deviceLabel: deviceLabel ?? this.deviceLabel,
        brand: brand ?? this.brand,
        model: model ?? this.model,
        imeiTail: imeiTail ?? this.imeiTail,
        reportedIssue: reportedIssue ?? this.reportedIssue,
        diagnosis: diagnosis ?? this.diagnosis,
        status: status ?? this.status,
        priority: priority ?? this.priority,
        technicianNotes: technicianNotes ?? this.technicianNotes,
        estimatedCost:
            clearEstimatedCost ? null : (estimatedCost ?? this.estimatedCost),
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
        dirty: dirty ?? this.dirty,
      );
}

class RepairHistoryEntry {
  const RepairHistoryEntry({
    required this.id,
    required this.userId,
    this.jobId,
    required this.action,
    this.details,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String? jobId;
  final String action;
  final String? details;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final bool dirty;

  factory RepairHistoryEntry.fromMap(Map<String, dynamic> m) =>
      RepairHistoryEntry(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        jobId: asStringOrNull(m['job_id']),
        action: asString(m['action']),
        details: asStringOrNull(m['details']),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        deletedAt: asStringOrNull(m['deleted_at']),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'job_id': jobId,
        'action': action,
        'details': details,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }
}

class DeviceConnection {
  const DeviceConnection({
    required this.id,
    required this.userId,
    this.jobId,
    required this.deviceLabel,
    this.vendor,
    this.product,
    this.manufacturer,
    this.model,
    this.codename,
    this.androidVersion,
    this.buildNumber,
    this.processor,
    this.connectionTypes = const [],
    this.properties = const {},
    this.rawUsb = const {},
    required this.connectedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String? jobId;
  final String deviceLabel;
  final String? vendor;
  final String? product;
  final String? manufacturer;
  final String? model;
  final String? codename;
  final String? androidVersion;
  final String? buildNumber;
  final String? processor;
  final List<String> connectionTypes;
  final Map<String, String> properties;
  final Map<String, dynamic> rawUsb;
  final String connectedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final bool dirty;

  factory DeviceConnection.fromMap(Map<String, dynamic> m) => DeviceConnection(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        jobId: asStringOrNull(m['job_id']),
        deviceLabel: asString(m['device_label']),
        vendor: asStringOrNull(m['vendor']),
        product: asStringOrNull(m['product']),
        manufacturer: asStringOrNull(m['manufacturer']),
        model: asStringOrNull(m['model']),
        codename: asStringOrNull(m['codename']),
        androidVersion: asStringOrNull(m['android_version']),
        buildNumber: asStringOrNull(m['build_number']),
        processor: asStringOrNull(m['processor']),
        connectionTypes: asStringList(m['connection_types']),
        properties:
            asMap(m['properties']).map((k, v) => MapEntry(k, v.toString())),
        rawUsb: asMap(m['raw_usb']),
        connectedAt: asString(m['connected_at'], nowIso()),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        deletedAt: asStringOrNull(m['deleted_at']),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'job_id': jobId,
        'device_label': deviceLabel,
        'vendor': vendor,
        'product': product,
        'manufacturer': manufacturer,
        'model': model,
        'codename': codename,
        'android_version': androidVersion,
        'build_number': buildNumber,
        'processor': processor,
        'connection_types': encodeJson(connectionTypes),
        'properties': encodeJson(properties),
        'raw_usb': encodeJson(rawUsb),
        'connected_at': connectedAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }
}

/// Download tracker kinds. Must stay in sync with the `downloads.kind` check
/// constraint in `supabase/migrations/20261228000100_schema.sql`.
const List<StatusOption> kDownloadKinds = [
  StatusOption('firmware', 'Firmware package'),
  StatusOption('document', 'Document / schematic'),
  StatusOption('guide', 'Guide / reference'),
];

/// Download tracker states. Must stay in sync with the `downloads.status`
/// check constraint. The app never downloads files itself: a technician records
/// progress while fetching from the official source on a workstation.
const List<StatusOption> kDownloadStatuses = [
  StatusOption('queued', 'To fetch'),
  StatusOption('downloading', 'Fetching on workstation'),
  StatusOption('verifying', 'Checking checksum'),
  StatusOption('completed', 'Fetched'),
  StatusOption('failed', 'Problem - check source'),
  StatusOption('cancelled', 'Cancelled'),
];

String downloadKindLabel(String v) => kDownloadKinds
    .firstWhere((e) => e.value == v, orElse: () => StatusOption(v, v))
    .label;

String downloadStatusLabel(String v) => kDownloadStatuses
    .firstWhere((e) => e.value == v, orElse: () => StatusOption(v, v))
    .label;

String _validDownloadValue(
    Object? raw, List<StatusOption> options, String fallback) {
  final value = asString(raw, fallback);
  return options.any((e) => e.value == value) ? value : fallback;
}

class DownloadRecord {
  const DownloadRecord({
    required this.id,
    required this.userId,
    required this.kind,
    this.entityId,
    required this.title,
    this.sourceUrl,
    this.status = 'queued',
    this.bytesReceived = 0,
    this.totalBytes,
    this.checksum,
    this.checksumAlgorithm,
    this.checksumVerified,
    this.error,
    required this.createdAt,
    required this.updatedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String kind;
  final String? entityId;
  final String title;
  final String? sourceUrl;
  final String status;
  final int bytesReceived;
  final int? totalBytes;
  final String? checksum;
  final String? checksumAlgorithm;
  final bool? checksumVerified;
  final String? error;
  final String createdAt;
  final String updatedAt;
  final bool dirty;

  factory DownloadRecord.fromMap(Map<String, dynamic> m) => DownloadRecord(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        kind: _validDownloadValue(m['kind'], kDownloadKinds, 'guide'),
        entityId: asStringOrNull(m['entity_id']),
        title: asString(m['title']),
        sourceUrl: asStringOrNull(m['source_url']),
        status: _validDownloadValue(m['status'], kDownloadStatuses, 'queued'),
        bytesReceived: asInt(m['bytes_received']),
        totalBytes: asIntOrNull(m['total_bytes']),
        checksum: asStringOrNull(m['checksum']),
        checksumAlgorithm: asStringOrNull(m['checksum_algorithm']),
        checksumVerified: m['checksum_verified'] == null
            ? null
            : asBool(m['checksum_verified']),
        error: asStringOrNull(m['error']),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'kind': kind,
        'entity_id': entityId,
        'title': title,
        'source_url': sourceUrl,
        'status': status,
        'bytes_received': bytesReceived,
        'total_bytes': totalBytes,
        'checksum': checksum,
        'checksum_algorithm': checksumAlgorithm,
        'checksum_verified':
            checksumVerified == null ? null : (checksumVerified! ? 1 : 0),
        'error': error,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    if (checksumVerified != null) m['checksum_verified'] = checksumVerified;
    return m;
  }

  DownloadRecord copyWith({
    String? status,
    int? bytesReceived,
    int? totalBytes,
    bool? checksumVerified,
    bool clearChecksumVerified = false,
    String? error,
    String? updatedAt,
    bool? dirty,
  }) =>
      DownloadRecord(
        id: id,
        userId: userId,
        kind: kind,
        entityId: entityId,
        title: title,
        sourceUrl: sourceUrl,
        status: status ?? this.status,
        bytesReceived: bytesReceived ?? this.bytesReceived,
        totalBytes: totalBytes ?? this.totalBytes,
        checksum: checksum,
        checksumAlgorithm: checksumAlgorithm,
        checksumVerified: clearChecksumVerified
            ? null
            : (checksumVerified ?? this.checksumVerified),
        error: error ?? this.error,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        dirty: dirty ?? this.dirty,
      );
}

class Favorite {
  const Favorite({
    required this.id,
    required this.userId,
    required this.entityType,
    required this.entityId,
    required this.createdAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String entityType;
  final String entityId;
  final String createdAt;
  final bool dirty;

  factory Favorite.fromMap(Map<String, dynamic> m) => Favorite(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        entityType: asString(m['entity_type']),
        entityId: asString(m['entity_id']),
        createdAt: asString(m['created_at'], nowIso()),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'entity_type': entityType,
        'entity_id': entityId,
        'created_at': createdAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }
}

class AuditLog {
  const AuditLog({
    required this.id,
    required this.userId,
    required this.action,
    this.entityType,
    this.entityId,
    this.details = const {},
    required this.createdAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String action;
  final String? entityType;
  final String? entityId;
  final Map<String, dynamic> details;
  final String createdAt;
  final bool dirty;

  factory AuditLog.fromMap(Map<String, dynamic> m) => AuditLog(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        action: asString(m['action']),
        entityType: asStringOrNull(m['entity_type']),
        entityId: asStringOrNull(m['entity_id']),
        details: asMap(m['details']),
        createdAt: asString(m['created_at'], nowIso()),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'details': encodeJson(details),
        'created_at': createdAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final m = toDbMap();
    m.remove('dirty');
    return m;
  }
}

/// Local-only record of a recovery assistant run. Not synced (not one of the 25 tables).
class DiagnosticSession {
  const DiagnosticSession({
    required this.id,
    required this.userId,
    required this.procedureId,
    required this.procedureSlug,
    required this.procedureTitle,
    this.answers = const [],
    this.outcomeNode,
    this.outcomeTitle,
    this.outcomeSummary,
    this.requiresFlash = false,
    this.flashBlocked = false,
    this.status = 'completed',
    required this.createdAt,
    required this.updatedAt,
    this.dirty = true,
  });

  final String id;
  final String userId;
  final String procedureId;
  final String procedureSlug;
  final String procedureTitle;
  final List<Map<String, dynamic>> answers;
  final String? outcomeNode;
  final String? outcomeTitle;
  final String? outcomeSummary;
  final bool requiresFlash;
  final bool flashBlocked;
  final String status;
  final String createdAt;
  final String updatedAt;
  final bool dirty;

  factory DiagnosticSession.fromMap(Map<String, dynamic> m) =>
      DiagnosticSession(
        id: asString(m['id']),
        userId: asString(m['user_id']),
        procedureId: asString(m['procedure_id']),
        procedureSlug: asString(m['procedure_slug']),
        procedureTitle: asString(m['procedure_title']),
        answers: asMapList(m['answers']),
        outcomeNode: asStringOrNull(m['outcome_node']),
        outcomeTitle: asStringOrNull(m['outcome_title']),
        outcomeSummary: asStringOrNull(m['outcome_summary']),
        requiresFlash: asBool(m['requires_flash']),
        flashBlocked: asBool(m['flash_blocked']),
        status: asString(m['status'], 'completed'),
        createdAt: asString(m['created_at'], nowIso()),
        updatedAt: asString(m['updated_at'], nowIso()),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'user_id': userId,
        'procedure_id': procedureId,
        'procedure_slug': procedureSlug,
        'procedure_title': procedureTitle,
        'answers': encodeJson(answers),
        'outcome_node': outcomeNode,
        'outcome_title': outcomeTitle,
        'outcome_summary': outcomeSummary,
        'requires_flash': requiresFlash ? 1 : 0,
        'flash_blocked': flashBlocked ? 1 : 0,
        'status': status,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'dirty': dirty ? 1 : 0,
      };
}
