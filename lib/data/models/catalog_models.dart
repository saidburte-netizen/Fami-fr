import 'common.dart';

class Brand {
  const Brand({
    required this.id,
    required this.name,
    this.country,
    this.website,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? country;
  final String? website;
  final String? updatedAt;

  factory Brand.fromMap(Map<String, dynamic> m) => Brand(
        id: asString(m['id']),
        name: asString(m['name']),
        country: asStringOrNull(m['country']),
        website: asStringOrNull(m['website']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'country': country,
        'website': website,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class Processor {
  const Processor({
    required this.id,
    required this.vendorGroup,
    this.vendor,
    this.family,
    required this.marketingName,
    this.modelNumber,
    this.architecture,
    this.processNm,
    this.gpu,
    this.releaseYear,
    this.summary,
    this.identificationProcedure,
    this.usbModes = const [],
    this.diagnosticProcedure,
    this.recoveryProcedure,
    this.knownErrors = const [],
    this.compatibilityWarnings,
    this.docsUrl,
    this.updatedAt,
  });

  final String id;
  final String vendorGroup;
  final String? vendor;
  final String? family;
  final String marketingName;
  final String? modelNumber;
  final String? architecture;
  final String? processNm;
  final String? gpu;
  final int? releaseYear;
  final String? summary;
  final String? identificationProcedure;
  final List<String> usbModes;
  final String? diagnosticProcedure;
  final String? recoveryProcedure;
  final List<Map<String, dynamic>> knownErrors;
  final String? compatibilityWarnings;
  final String? docsUrl;
  final String? updatedAt;

  factory Processor.fromMap(Map<String, dynamic> m) => Processor(
        id: asString(m['id']),
        vendorGroup: asString(m['vendor_group'], 'Other'),
        vendor: asStringOrNull(m['vendor']),
        family: asStringOrNull(m['family']),
        marketingName: asString(m['marketing_name']),
        modelNumber: asStringOrNull(m['model_number']),
        architecture: asStringOrNull(m['architecture']),
        processNm: asStringOrNull(m['process_nm']),
        gpu: asStringOrNull(m['gpu']),
        releaseYear: asIntOrNull(m['release_year']),
        summary: asStringOrNull(m['summary']),
        identificationProcedure: asStringOrNull(m['identification_procedure']),
        usbModes: asStringList(m['usb_modes']),
        diagnosticProcedure: asStringOrNull(m['diagnostic_procedure']),
        recoveryProcedure: asStringOrNull(m['recovery_procedure']),
        knownErrors: asMapList(m['known_errors']),
        compatibilityWarnings: asStringOrNull(m['compatibility_warnings']),
        docsUrl: asStringOrNull(m['docs_url']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'vendor_group': vendorGroup,
        'vendor': vendor,
        'family': family,
        'marketing_name': marketingName,
        'model_number': modelNumber,
        'architecture': architecture,
        'process_nm': processNm,
        'gpu': gpu,
        'release_year': releaseYear,
        'summary': summary,
        'identification_procedure': identificationProcedure,
        'usb_modes': encodeJson(usbModes),
        'diagnostic_procedure': diagnosticProcedure,
        'recovery_procedure': recoveryProcedure,
        'known_errors': encodeJson(knownErrors),
        'compatibility_warnings': compatibilityWarnings,
        'docs_url': docsUrl,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class Device {
  const Device({
    required this.id,
    required this.brandId,
    this.brandName,
    required this.modelName,
    this.modelNumbers = const [],
    this.codename,
    this.releaseYear,
    this.launchOs,
    this.notes,
    this.verified = false,
    this.updatedAt,
  });

  final String id;
  final String brandId;
  final String? brandName;
  final String modelName;
  final List<String> modelNumbers;
  final String? codename;
  final int? releaseYear;
  final String? launchOs;
  final String? notes;
  final bool verified;
  final String? updatedAt;

  factory Device.fromMap(Map<String, dynamic> m) => Device(
        id: asString(m['id']),
        brandId: asString(m['brand_id']),
        brandName: asStringOrNull(m['brand_name']),
        modelName: asString(m['model_name']),
        modelNumbers: asStringList(m['model_numbers']),
        codename: asStringOrNull(m['codename']),
        releaseYear: asIntOrNull(m['release_year']),
        launchOs: asStringOrNull(m['launch_os']),
        notes: asStringOrNull(m['notes']),
        verified: asBool(m['verified']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'brand_id': brandId,
        'brand_name': brandName,
        'model_name': modelName,
        'model_numbers': encodeJson(modelNumbers),
        'codename': codename,
        'release_year': releaseYear,
        'launch_os': launchOs,
        'notes': notes,
        'verified': verified ? 1 : 0,
        'updated_at': updatedAt ?? nowIso(),
      };

  Map<String, dynamic> toRemoteMap() {
    final map = toDbMap();
    map.remove('brand_name');
    map['verified'] = verified;
    return map;
  }
}

class DeviceProcessor {
  const DeviceProcessor({
    required this.deviceId,
    required this.processorId,
    this.isPrimary = false,
  });

  final String deviceId;
  final String processorId;
  final bool isPrimary;

  factory DeviceProcessor.fromMap(Map<String, dynamic> m) => DeviceProcessor(
        deviceId: asString(m['device_id']),
        processorId: asString(m['processor_id']),
        isPrimary: asBool(m['is_primary']),
      );

  Map<String, dynamic> toDbMap() => {
        'device_id': deviceId,
        'processor_id': processorId,
        'is_primary': isPrimary ? 1 : 0,
      };
}

class Firmware {
  const Firmware({
    required this.id,
    this.brandId,
    required this.brandName,
    this.deviceId,
    required this.modelName,
    required this.codename,
    this.region,
    this.androidVersion,
    this.buildNumber,
    this.firmwareVersion,
    this.sourceType = 'official_page',
    this.sourceName,
    required this.sourceUrl,
    this.fileSizeBytes,
    this.checksum,
    this.checksumAlgorithm,
    this.compatibilityNotes,
    this.releaseNotes,
    this.publishedAt,
    this.verificationStatus = 'community_unverified',
    this.verified = false,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.dirty = false,
  });

  final String id;
  final String? brandId;
  final String brandName;
  final String? deviceId;
  final String modelName;
  final String codename;
  final String? region;
  final String? androidVersion;
  final String? buildNumber;
  final String? firmwareVersion;
  final String sourceType;
  final String? sourceName;
  final String sourceUrl;
  final int? fileSizeBytes;
  final String? checksum;
  final String? checksumAlgorithm;
  final String? compatibilityNotes;
  final String? releaseNotes;
  final String? publishedAt;
  final String verificationStatus;
  final bool verified;
  final String? createdBy;
  final String? createdAt;
  final String? updatedAt;
  final String? deletedAt;
  final bool dirty;

  bool get isDeleted => deletedAt != null;

  factory Firmware.fromMap(Map<String, dynamic> m) => Firmware(
        id: asString(m['id']),
        brandId: asStringOrNull(m['brand_id']),
        brandName: asString(m['brand_name']),
        deviceId: asStringOrNull(m['device_id']),
        modelName: asString(m['model_name']),
        codename: asString(m['codename']),
        region: asStringOrNull(m['region']),
        androidVersion: asStringOrNull(m['android_version']),
        buildNumber: asStringOrNull(m['build_number']),
        firmwareVersion: asStringOrNull(m['firmware_version']),
        sourceType: asString(m['source_type'], 'official_page'),
        sourceName: asStringOrNull(m['source_name']),
        sourceUrl: asString(m['source_url']),
        fileSizeBytes: asIntOrNull(m['file_size_bytes']),
        checksum: asStringOrNull(m['checksum']),
        checksumAlgorithm: asStringOrNull(m['checksum_algorithm']),
        compatibilityNotes: asStringOrNull(m['compatibility_notes']),
        releaseNotes: asStringOrNull(m['release_notes']),
        publishedAt: asStringOrNull(m['published_at']),
        verificationStatus:
            asString(m['verification_status'], 'community_unverified'),
        verified: asBool(m['verified']),
        createdBy: asStringOrNull(m['created_by']),
        createdAt: asStringOrNull(m['created_at']),
        updatedAt: asStringOrNull(m['updated_at']),
        deletedAt: asStringOrNull(m['deleted_at']),
        dirty: asBool(m['dirty']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'brand_id': brandId,
        'brand_name': brandName,
        'device_id': deviceId,
        'model_name': modelName,
        'codename': codename,
        'region': region,
        'android_version': androidVersion,
        'build_number': buildNumber,
        'firmware_version': firmwareVersion,
        'source_type': sourceType,
        'source_name': sourceName,
        'source_url': sourceUrl,
        'file_size_bytes': fileSizeBytes,
        'checksum': checksum,
        'checksum_algorithm': checksumAlgorithm,
        'compatibility_notes': compatibilityNotes,
        'release_notes': releaseNotes,
        'published_at': publishedAt,
        'verification_status': verificationStatus,
        'verified': verified ? 1 : 0,
        'created_by': createdBy,
        'created_at': createdAt,
        'updated_at': updatedAt ?? nowIso(),
        'deleted_at': deletedAt,
        'dirty': dirty ? 1 : 0,
      };

  Map<String, dynamic> toRemoteMap() {
    final map = toDbMap();
    map.remove('dirty');
    map['verified'] = verified;
    return map;
  }

  Firmware copyWith({
    String? brandId,
    bool clearBrandId = false,
    String? brandName,
    String? deviceId,
    bool clearDeviceId = false,
    String? modelName,
    String? codename,
    String? region,
    bool clearRegion = false,
    String? androidVersion,
    String? buildNumber,
    String? firmwareVersion,
    String? sourceType,
    String? sourceName,
    String? sourceUrl,
    int? fileSizeBytes,
    bool clearFileSize = false,
    String? checksum,
    String? checksumAlgorithm,
    String? compatibilityNotes,
    String? releaseNotes,
    String? publishedAt,
    String? verificationStatus,
    bool? verified,
    String? createdBy,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    bool? dirty,
  }) {
    return Firmware(
      id: id,
      brandId: clearBrandId ? null : (brandId ?? this.brandId),
      brandName: brandName ?? this.brandName,
      deviceId: clearDeviceId ? null : (deviceId ?? this.deviceId),
      modelName: modelName ?? this.modelName,
      codename: codename ?? this.codename,
      region: clearRegion ? null : (region ?? this.region),
      androidVersion: androidVersion ?? this.androidVersion,
      buildNumber: buildNumber ?? this.buildNumber,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      sourceType: sourceType ?? this.sourceType,
      sourceName: sourceName ?? this.sourceName,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      fileSizeBytes:
          clearFileSize ? null : (fileSizeBytes ?? this.fileSizeBytes),
      checksum: checksum ?? this.checksum,
      checksumAlgorithm: checksumAlgorithm ?? this.checksumAlgorithm,
      compatibilityNotes: compatibilityNotes ?? this.compatibilityNotes,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      publishedAt: publishedAt ?? this.publishedAt,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      verified: verified ?? this.verified,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      dirty: dirty ?? this.dirty,
    );
  }
}

class FirmwareSource {
  const FirmwareSource({
    required this.id,
    required this.brandName,
    required this.title,
    required this.url,
    this.sourceType,
    this.description,
    this.verified = false,
    this.updatedAt,
  });

  final String id;
  final String brandName;
  final String title;
  final String url;
  final String? sourceType;
  final String? description;
  final bool verified;
  final String? updatedAt;

  factory FirmwareSource.fromMap(Map<String, dynamic> m) => FirmwareSource(
        id: asString(m['id']),
        brandName: asString(m['brand_name']),
        title: asString(m['title']),
        url: asString(m['url']),
        sourceType: asStringOrNull(m['source_type']),
        description: asStringOrNull(m['description']),
        verified: asBool(m['verified']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'brand_name': brandName,
        'title': title,
        'url': url,
        'source_type': sourceType,
        'description': description,
        'verified': verified ? 1 : 0,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class Driver {
  const Driver({
    required this.id,
    required this.name,
    required this.category,
    this.vendor,
    this.supportedOs = const [],
    this.description,
    this.installationSteps = const [],
    required this.officialUrl,
    this.compatibility,
    this.troubleshooting = const [],
    this.androidInstallable = false,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String category;
  final String? vendor;
  final List<String> supportedOs;
  final String? description;
  final List<String> installationSteps;
  final String officialUrl;
  final String? compatibility;
  final List<String> troubleshooting;
  final bool androidInstallable;
  final String? updatedAt;

  factory Driver.fromMap(Map<String, dynamic> m) => Driver(
        id: asString(m['id']),
        name: asString(m['name']),
        category: asString(m['category']),
        vendor: asStringOrNull(m['vendor']),
        supportedOs: asStringList(m['supported_os']),
        description: asStringOrNull(m['description']),
        installationSteps: asStringList(m['installation_steps']),
        officialUrl: asString(m['official_url']),
        compatibility: asStringOrNull(m['compatibility']),
        troubleshooting: asStringList(m['troubleshooting']),
        androidInstallable: asBool(m['android_installable']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'category': category,
        'vendor': vendor,
        'supported_os': encodeJson(supportedOs),
        'description': description,
        'installation_steps': encodeJson(installationSteps),
        'official_url': officialUrl,
        'compatibility': compatibility,
        'troubleshooting': encodeJson(troubleshooting),
        'android_installable': androidInstallable ? 1 : 0,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class ServicingTool {
  const ServicingTool({
    required this.id,
    required this.name,
    this.vendor,
    this.category,
    this.description,
    required this.officialUrl,
    this.license,
    this.platforms = const [],
    this.authorizedChannelsOnly = false,
    this.notes,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? vendor;
  final String? category;
  final String? description;
  final String officialUrl;
  final String? license;
  final List<String> platforms;
  final bool authorizedChannelsOnly;
  final String? notes;
  final String? updatedAt;

  factory ServicingTool.fromMap(Map<String, dynamic> m) => ServicingTool(
        id: asString(m['id']),
        name: asString(m['name']),
        vendor: asStringOrNull(m['vendor']),
        category: asStringOrNull(m['category']),
        description: asStringOrNull(m['description']),
        officialUrl: asString(m['official_url']),
        license: asStringOrNull(m['license']),
        platforms: asStringList(m['platforms']),
        authorizedChannelsOnly: asBool(m['authorized_channels_only']),
        notes: asStringOrNull(m['notes']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'vendor': vendor,
        'category': category,
        'description': description,
        'official_url': officialUrl,
        'license': license,
        'platforms': encodeJson(platforms),
        'authorized_channels_only': authorizedChannelsOnly ? 1 : 0,
        'notes': notes,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class ToolCompatibility {
  const ToolCompatibility({
    required this.id,
    required this.toolId,
    required this.processorId,
    this.notes,
  });

  final String id;
  final String toolId;
  final String processorId;
  final String? notes;

  factory ToolCompatibility.fromMap(Map<String, dynamic> m) =>
      ToolCompatibility(
        id: asString(m['id']),
        toolId: asString(m['tool_id']),
        processorId: asString(m['processor_id']),
        notes: asStringOrNull(m['notes']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'tool_id': toolId,
        'processor_id': processorId,
        'notes': notes,
      };
}

class DiagnosticCategory {
  const DiagnosticCategory({
    required this.id,
    required this.slug,
    required this.name,
    this.description,
    this.icon,
    this.sortOrder = 0,
    this.updatedAt,
  });

  final String id;
  final String slug;
  final String name;
  final String? description;
  final String? icon;
  final int sortOrder;
  final String? updatedAt;

  factory DiagnosticCategory.fromMap(Map<String, dynamic> m) =>
      DiagnosticCategory(
        id: asString(m['id']),
        slug: asString(m['slug']),
        name: asString(m['name']),
        description: asStringOrNull(m['description']),
        icon: asStringOrNull(m['icon']),
        sortOrder: asInt(m['sort_order']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'slug': slug,
        'name': name,
        'description': description,
        'icon': icon,
        'sort_order': sortOrder,
        'updated_at': updatedAt ?? nowIso(),
      };
}

// --------------------------------------------------------------------------- decision tree

class DecisionOption {
  const DecisionOption({required this.label, required this.next});

  final String label;
  final String next;

  factory DecisionOption.fromMap(Map<String, dynamic> m) => DecisionOption(
        label: asString(m['label']),
        next: asString(m['next']),
      );

  Map<String, dynamic> toMap() => {'label': label, 'next': next};
}

class DecisionNode {
  const DecisionNode({
    required this.id,
    required this.type,
    this.text,
    this.help,
    this.options = const [],
    this.checkpoint,
    this.title,
    this.level,
    this.summary,
    this.actions = const [],
    this.warnings = const [],
    this.nextSteps = const [],
    this.requiresFlash = false,
  });

  final String id;

  /// `question` or `outcome`.
  final String type;
  final String? text;
  final String? help;
  final List<DecisionOption> options;
  final String? checkpoint;
  final String? title;
  final String? level;
  final String? summary;
  final List<String> actions;
  final List<String> warnings;
  final List<String> nextSteps;
  final bool requiresFlash;

  bool get isQuestion => type == 'question';
  bool get isOutcome => type == 'outcome';

  factory DecisionNode.fromMap(String id, Map<String, dynamic> m) {
    final rawOptions = asMapList(m['options']);
    return DecisionNode(
      id: id,
      type: asString(m['type'], 'question'),
      text: asStringOrNull(m['text']),
      help: asStringOrNull(m['help']),
      options: rawOptions
          .map((o) => DecisionOption(
                label: asString(o['label']),
                next: asString(o['next']),
              ))
          .toList(),
      checkpoint: asStringOrNull(m['checkpoint']),
      title: asStringOrNull(m['title']),
      level: asStringOrNull(m['level']),
      summary: asStringOrNull(m['summary']),
      actions: asStringList(m['actions']),
      warnings: asStringList(m['warnings']),
      nextSteps: asStringList(m['next_steps']),
      requiresFlash: asBool(m['requires_flash']),
    );
  }

  Map<String, dynamic> toMap() => {
        'type': type,
        if (text != null) 'text': text,
        if (help != null) 'help': help,
        if (isQuestion) 'options': options.map((o) => o.toMap()).toList(),
        if (checkpoint != null) 'checkpoint': checkpoint,
        if (title != null) 'title': title,
        if (level != null) 'level': level,
        if (summary != null) 'summary': summary,
        if (actions.isNotEmpty) 'actions': actions,
        if (warnings.isNotEmpty) 'warnings': warnings,
        if (nextSteps.isNotEmpty) 'next_steps': nextSteps,
        if (isOutcome) 'requires_flash': requiresFlash,
      };
}

class DecisionTree {
  const DecisionTree({required this.start, required this.nodes});

  final String start;
  final Map<String, DecisionNode> nodes;

  factory DecisionTree.fromJson(Map<String, dynamic> m) {
    final rawNodes = asMap(m['nodes']);
    final nodes = <String, DecisionNode>{};
    rawNodes.forEach((key, value) {
      if (value is Map) {
        nodes[key] =
            DecisionNode.fromMap(key, Map<String, dynamic>.from(value));
      }
    });
    return DecisionTree(start: asString(m['start'], 'start'), nodes: nodes);
  }

  DecisionNode? node(String? id) => id == null ? null : nodes[id];

  Map<String, dynamic> toJson() => {
        'start': start,
        'nodes': {for (final e in nodes.entries) e.key: e.value.toMap()},
      };
}

class DiagnosticProcedure {
  const DiagnosticProcedure({
    required this.id,
    required this.categoryId,
    required this.slug,
    required this.title,
    this.summary,
    this.difficulty = 'moderate',
    this.possibleCauses = const [],
    this.initialChecks = const [],
    this.diagnosticSteps = const [],
    this.softwareSteps = const [],
    this.hardwareSteps = const [],
    this.requiredTools = const [],
    this.risks = const [],
    this.nextSteps = const [],
    this.redFlags = const [],
    required this.decisionTree,
    this.updatedAt,
  });

  final String id;
  final String categoryId;
  final String slug;
  final String title;
  final String? summary;
  final String difficulty;
  final List<String> possibleCauses;
  final List<String> initialChecks;
  final List<String> diagnosticSteps;
  final List<String> softwareSteps;
  final List<String> hardwareSteps;
  final List<String> requiredTools;
  final List<String> risks;
  final List<String> nextSteps;
  final List<String> redFlags;
  final DecisionTree decisionTree;
  final String? updatedAt;

  factory DiagnosticProcedure.fromMap(Map<String, dynamic> m) =>
      DiagnosticProcedure(
        id: asString(m['id']),
        categoryId: asString(m['category_id']),
        slug: asString(m['slug']),
        title: asString(m['title']),
        summary: asStringOrNull(m['summary']),
        difficulty: asString(m['difficulty'], 'moderate'),
        possibleCauses: asStringList(m['possible_causes']),
        initialChecks: asStringList(m['initial_checks']),
        diagnosticSteps: asStringList(m['diagnostic_steps']),
        softwareSteps: asStringList(m['software_steps']),
        hardwareSteps: asStringList(m['hardware_steps']),
        requiredTools: asStringList(m['required_tools']),
        risks: asStringList(m['risks']),
        nextSteps: asStringList(m['next_steps']),
        redFlags: asStringList(m['red_flags']),
        decisionTree: DecisionTree.fromJson(asMap(m['decision_tree'])),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'category_id': categoryId,
        'slug': slug,
        'title': title,
        'summary': summary,
        'difficulty': difficulty,
        'possible_causes': encodeJson(possibleCauses),
        'initial_checks': encodeJson(initialChecks),
        'diagnostic_steps': encodeJson(diagnosticSteps),
        'software_steps': encodeJson(softwareSteps),
        'hardware_steps': encodeJson(hardwareSteps),
        'required_tools': encodeJson(requiredTools),
        'risks': encodeJson(risks),
        'next_steps': encodeJson(nextSteps),
        'red_flags': encodeJson(redFlags),
        'decision_tree': encodeJson(decisionTree.toJson()),
        'updated_at': updatedAt ?? nowIso(),
      };
}

class RepairGuide {
  const RepairGuide({
    required this.id,
    required this.slug,
    required this.title,
    required this.category,
    this.brandName = 'All brands',
    this.modelName = 'Generic procedure',
    this.processor = 'Generic',
    this.symptoms = const [],
    this.toolsRequired = const [],
    this.warnings = const [],
    this.difficulty = 'moderate',
    this.overview,
    this.relatedSlugs = const [],
    this.tags = const [],
    this.updatedAt,
  });

  final String id;
  final String slug;
  final String title;
  final String category;
  final String brandName;
  final String modelName;
  final String processor;
  final List<String> symptoms;
  final List<String> toolsRequired;
  final List<String> warnings;
  final String difficulty;
  final String? overview;
  final List<String> relatedSlugs;
  final List<String> tags;
  final String? updatedAt;

  factory RepairGuide.fromMap(Map<String, dynamic> m) => RepairGuide(
        id: asString(m['id']),
        slug: asString(m['slug']),
        title: asString(m['title']),
        category: asString(m['category']),
        brandName: asString(m['brand_name'], 'All brands'),
        modelName: asString(m['model_name'], 'Generic procedure'),
        processor: asString(m['processor'], 'Generic'),
        symptoms: asStringList(m['symptoms']),
        toolsRequired: asStringList(m['tools_required']),
        warnings: asStringList(m['warnings']),
        difficulty: asString(m['difficulty'], 'moderate'),
        overview: asStringOrNull(m['overview']),
        relatedSlugs: asStringList(m['related_slugs']),
        tags: asStringList(m['tags']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'slug': slug,
        'title': title,
        'category': category,
        'brand_name': brandName,
        'model_name': modelName,
        'processor': processor,
        'symptoms': encodeJson(symptoms),
        'tools_required': encodeJson(toolsRequired),
        'warnings': encodeJson(warnings),
        'difficulty': difficulty,
        'overview': overview,
        'related_slugs': encodeJson(relatedSlugs),
        'tags': encodeJson(tags),
        'updated_at': updatedAt ?? nowIso(),
      };
}

class GuideStep {
  const GuideStep({
    required this.id,
    required this.guideId,
    required this.stepOrder,
    required this.title,
    required this.body,
    this.warning,
    this.updatedAt,
  });

  final String id;
  final String guideId;
  final int stepOrder;
  final String title;
  final String body;
  final String? warning;
  final String? updatedAt;

  factory GuideStep.fromMap(Map<String, dynamic> m) => GuideStep(
        id: asString(m['id']),
        guideId: asString(m['guide_id']),
        stepOrder: asInt(m['step_order'], 1),
        title: asString(m['title']),
        body: asString(m['body']),
        warning: asStringOrNull(m['warning']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'guide_id': guideId,
        'step_order': stepOrder,
        'title': title,
        'body': body,
        'warning': warning,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class FaultCode {
  const FaultCode({
    required this.id,
    required this.code,
    this.brandName = 'Generic',
    this.category,
    this.description,
    this.causes = const [],
    this.resolution,
    this.severity = 'medium',
    this.updatedAt,
  });

  final String id;
  final String code;
  final String brandName;
  final String? category;
  final String? description;
  final List<String> causes;
  final String? resolution;
  final String severity;
  final String? updatedAt;

  factory FaultCode.fromMap(Map<String, dynamic> m) => FaultCode(
        id: asString(m['id']),
        code: asString(m['code']),
        brandName: asString(m['brand_name'], 'Generic'),
        category: asStringOrNull(m['category']),
        description: asStringOrNull(m['description']),
        causes: asStringList(m['causes']),
        resolution: asStringOrNull(m['resolution']),
        severity: asString(m['severity'], 'medium'),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'code': code,
        'brand_name': brandName,
        'category': category,
        'description': description,
        'causes': encodeJson(causes),
        'resolution': resolution,
        'severity': severity,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.body,
    this.severity = 'info',
    this.active = true,
    this.publishedAt,
    this.expiresAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final String severity;
  final bool active;
  final String? publishedAt;
  final String? expiresAt;
  final String? updatedAt;

  bool isVisibleAt(DateTime now) {
    if (!active) return false;
    final exp = parseDate(expiresAt);
    if (exp != null && !exp.isAfter(now)) return false;
    return true;
  }

  factory Announcement.fromMap(Map<String, dynamic> m) => Announcement(
        id: asString(m['id']),
        title: asString(m['title']),
        body: asString(m['body']),
        severity: asString(m['severity'], 'info'),
        active: asBool(m['active'], true),
        publishedAt: asStringOrNull(m['published_at']),
        expiresAt: asStringOrNull(m['expires_at']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'body': body,
        'severity': severity,
        'active': active ? 1 : 0,
        'published_at': publishedAt ?? nowIso(),
        'expires_at': expiresAt,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class AppSetting {
  const AppSetting({
    required this.key,
    required this.value,
    this.description,
    this.isPublic = false,
    this.updatedAt,
  });

  final String key;
  final Map<String, dynamic> value;
  final String? description;
  final bool isPublic;
  final String? updatedAt;

  factory AppSetting.fromMap(Map<String, dynamic> m) => AppSetting(
        key: asString(m['key']),
        value: asMap(m['value']),
        description: asStringOrNull(m['description']),
        isPublic: asBool(m['is_public']),
        updatedAt: asStringOrNull(m['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'key': key,
        'value': encodeJson(value),
        'description': description,
        'is_public': isPublic ? 1 : 0,
        'updated_at': updatedAt ?? nowIso(),
      };
}

class UnlockingStep {
  const UnlockingStep({required this.title, required this.body});

  final String title;
  final String body;

  factory UnlockingStep.fromMap(Map<String, dynamic> m) => UnlockingStep(
        title: asString(m['title']),
        body: asString(m['body']),
      );
}

class UnlockingWorkflow {
  const UnlockingWorkflow({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    this.eligibility = const [],
    this.requirements = const [],
    this.steps = const [],
    this.warnings = const [],
    this.officialUrl,
    this.officialLabel,
  });

  final String id;
  final String category;
  final String title;
  final String summary;
  final List<String> eligibility;
  final List<String> requirements;
  final List<UnlockingStep> steps;
  final List<String> warnings;
  final String? officialUrl;
  final String? officialLabel;

  factory UnlockingWorkflow.fromMap(Map<String, dynamic> m) {
    final rawSteps = asMapList(m['steps']);
    return UnlockingWorkflow(
      id: asString(m['id']),
      category: asString(m['category']),
      title: asString(m['title']),
      summary: asString(m['summary']),
      eligibility: asStringList(m['eligibility']),
      requirements: asStringList(m['requirements']),
      steps: rawSteps
          .map((s) => UnlockingStep(
                title: asString(s['title']),
                body: asString(s['body']),
              ))
          .toList(),
      warnings: asStringList(m['warnings']),
      officialUrl: asStringOrNull(m['official_url']),
      officialLabel: asStringOrNull(m['official_label']),
    );
  }
}
