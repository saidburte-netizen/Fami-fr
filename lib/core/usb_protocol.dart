/// Pure-Dart USB classification and ADB wire-format helpers.
///
/// Keeping these functions free of Flutter/platform imports makes them unit-testable
/// and documents exactly how raw USB data from the Kotlin host channel is interpreted.
library;

class UsbInterfaceRef {
  const UsbInterfaceRef({
    required this.interfaceClass,
    required this.subclass,
    required this.protocol,
  });

  final int interfaceClass;
  final int subclass;
  final int protocol;

  factory UsbInterfaceRef.fromDynamic(dynamic raw) {
    if (raw is Map) {
      return UsbInterfaceRef(
        interfaceClass: _toInt(raw['class'] ?? raw['interfaceClass']),
        subclass: _toInt(raw['subclass'] ?? raw['subClass']),
        protocol: _toInt(raw['protocol']),
      );
    }
    return const UsbInterfaceRef(interfaceClass: 0, subclass: 0, protocol: 0);
  }

  static int _toInt(dynamic v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

  bool get isAdb =>
      interfaceClass == 0xFF && subclass == 0x42 && protocol == 0x01;
  bool get isFastboot =>
      interfaceClass == 0xFF && subclass == 0x42 && protocol == 0x03;
  bool get isMtp =>
      interfaceClass == 0x06 && subclass == 0x01 && protocol == 0x01;
  bool get isPtp =>
      interfaceClass == 0x06 && subclass == 0x01 && protocol == 0x02;
  bool get isMassStorage => interfaceClass == 0x08;
  bool get isRndis =>
      interfaceClass == 0xE0 && subclass == 0x01 && protocol == 0x03;
  bool get isCdc => interfaceClass == 0x02 || interfaceClass == 0x0A;
  bool get isVendorSpecific => interfaceClass == 0xFF;

  String get descriptor {
    final buffer = StringBuffer(
        'class 0x${interfaceClass.toRadixString(16).padLeft(2, '0')}');
    if (interfaceClass == 0xFF || interfaceClass == 0x06) {
      buffer
        ..write(' / subclass 0x${subclass.toRadixString(16).padLeft(2, '0')}')
        ..write(' / protocol 0x${protocol.toRadixString(16).padLeft(2, '0')}');
    }
    return buffer.toString();
  }
}

/// Well-known USB vendor IDs used by phone and chipset makers.
const Map<int, String> kUsbVendors = {
  0x18D1: 'Google',
  0x04E8: 'Samsung',
  0x22B8: 'Motorola',
  0x0FCE: 'Sony',
  0x2717: 'Xiaomi',
  0x2A70: 'OnePlus',
  0x22D9: 'OPPO',
  0x2D95: 'vivo',
  0x05C6: 'Qualcomm',
  0x0E8D: 'MediaTek',
  0x1782: 'UNISOC / Spreadtrum',
  0x05AC: 'Apple',
  0x12D1: 'Huawei',
  0x0BB4: 'HTC',
  0x1004: 'LG',
  0x2916: 'ZTE',
  0x19D2: 'ZTE',
  0x2A96: 'realme',
  0x0B05: 'ASUS',
  0x1EBF: 'Nothing',
  0x1949: 'Amazon',
  0x1489: 'Honor?',
};

String? usbVendorName(int? vendorId) =>
    vendorId == null ? null : kUsbVendors[vendorId];

/// Connection categories the app knows how to explain.
class UsbConnectionKind {
  static const adb = 'adb';
  static const fastboot = 'fastboot';
  static const mtp = 'mtp';
  static const ptp = 'ptp';
  static const edl = 'edl';
  static const mediatekBrom = 'mediatek_brom';
  static const samsung = 'samsung';
  static const apple = 'apple';
  static const unisoc = 'unisoc';
  static const massStorage = 'mass_storage';
  static const rndis = 'rndis';
  static const composite = 'composite';
  static const unknown = 'unknown';
}

class UsbClassification {
  const UsbClassification({
    required this.kinds,
    required this.labels,
    required this.vendorName,
    required this.guidance,
  });

  /// Machine kinds, primary first.
  final List<String> kinds;

  /// Human labels aligned with [kinds].
  final List<String> labels;
  final String? vendorName;
  final String guidance;

  bool get canProbeAdb => kinds.contains(UsbConnectionKind.adb);
  bool get isRestrictedMode =>
      kinds.contains(UsbConnectionKind.edl) ||
      kinds.contains(UsbConnectionKind.mediatekBrom);

  String get primaryLabel => labels.isEmpty ? 'USB device' : labels.first;
}

/// Classifies a raw USB device into connection modes using its IDs and interface descriptors.
UsbClassification classifyUsbDevice({
  required int vendorId,
  required int productId,
  List<dynamic> interfaces = const [],
}) {
  final refs = interfaces.map(UsbInterfaceRef.fromDynamic).toList();
  final kinds = <String>[];
  void add(String kind) {
    if (!kinds.contains(kind)) kinds.add(kind);
  }

  if (vendorId == 0x05C6 && (productId == 0x9008 || productId == 0x900E)) {
    add(UsbConnectionKind.edl);
  }
  if (vendorId == 0x0E8D && (productId == 0x0003 || productId == 0x2000)) {
    add(UsbConnectionKind.mediatekBrom);
  }
  if (vendorId == 0x1782) add(UsbConnectionKind.unisoc);
  if (vendorId == 0x05AC) add(UsbConnectionKind.apple);

  if (refs.any((r) => r.isAdb)) add(UsbConnectionKind.adb);
  if (refs.any((r) => r.isFastboot)) add(UsbConnectionKind.fastboot);
  if (refs.any((r) => r.isMtp)) add(UsbConnectionKind.mtp);
  if (refs.any((r) => r.isPtp)) add(UsbConnectionKind.ptp);
  if (refs.any((r) => r.isMassStorage)) add(UsbConnectionKind.massStorage);
  if (refs.any((r) => r.isRndis)) add(UsbConnectionKind.rndis);

  // Vendor-only recognition when the device exposes no generic interface classes.
  if (kinds.isEmpty) {
    if (vendorId == 0x04E8) {
      add(UsbConnectionKind.samsung);
    } else if (refs.length > 1) {
      add(UsbConnectionKind.composite);
    } else {
      add(UsbConnectionKind.unknown);
    }
  }

  String labelFor(String kind) {
    switch (kind) {
      case UsbConnectionKind.adb:
        return 'ADB';
      case UsbConnectionKind.fastboot:
        return 'Fastboot';
      case UsbConnectionKind.mtp:
        return 'MTP';
      case UsbConnectionKind.ptp:
        return 'PTP';
      case UsbConnectionKind.edl:
        return 'EDL 9008';
      case UsbConnectionKind.mediatekBrom:
        return 'MediaTek BROM';
      case UsbConnectionKind.samsung:
        return 'Samsung USB';
      case UsbConnectionKind.apple:
        return 'Apple USB';
      case UsbConnectionKind.unisoc:
        return 'UNISOC USB';
      case UsbConnectionKind.massStorage:
        return 'Mass storage';
      case UsbConnectionKind.rndis:
        return 'USB tethering';
      case UsbConnectionKind.composite:
        return 'Composite USB';
      default:
        return 'USB device';
    }
  }

  final labels = kinds.map(labelFor).toList();
  final guidance = _guidanceFor(kinds);
  return UsbClassification(
    kinds: kinds,
    labels: labels,
    vendorName: usbVendorName(vendorId),
    guidance: guidance,
  );
}

String _guidanceFor(List<String> kinds) {
  if (kinds.contains(UsbConnectionKind.edl)) {
    return 'The phone is in Qualcomm EDL (Emergency Download, 9008) mode. Normal ADB and fastboot are '
        'unavailable here. Only OEM-signed Firehose packages for the exact model can be used, normally through an '
        'authorized service workstation. Phone Master Pro does not send EDL commands and recommends authorized '
        'service if the phone is stuck in this mode.';
  }
  if (kinds.contains(UsbConnectionKind.mediatekBrom)) {
    return 'The phone exposed a MediaTek BROM/preloader USB ID. This low-level mode is used by authorized service '
        'tools with signed Download Agent files. Phone Master Pro only identifies the mode and does not attempt '
        'BROM handshakes, format operations or lock bypasses.';
  }
  if (kinds.contains(UsbConnectionKind.fastboot)) {
    return 'Bootloader/fastboot interface detected. The app can list it, but fastboot commands must be run from a '
        'workstation (Android Platform Tools). Verify the codename with "fastboot getvar product" and never flash a '
        'locked bootloader.';
  }
  if (kinds.contains(UsbConnectionKind.adb)) {
    return 'ADB interface detected. Grant USB debugging authorization on the phone if prompted, then run the ADB '
        'probe to read build properties, battery and storage facts.';
  }
  if (kinds.contains(UsbConnectionKind.apple)) {
    return 'An Apple device is connected. iPhone/iPad recovery and restore require Finder (macOS) or Apple Devices '
        '(Windows) with Apple-signed software; this app only identifies the connection and links to official guidance.';
  }
  if (kinds.contains(UsbConnectionKind.mtp) ||
      kinds.contains(UsbConnectionKind.ptp)) {
    return 'The phone is in file-transfer (MTP/PTP) mode. Enable Developer options > USB debugging and switch to '
        'ADB to use the property probe, or keep MTP for file backup.';
  }
  if (kinds.contains(UsbConnectionKind.samsung)) {
    return 'Samsung USB device detected. If ADB is not shown, enable USB debugging; for firmware recovery use '
        'Samsung Smart Switch or an authorized Samsung service center.';
  }
  if (kinds.contains(UsbConnectionKind.unisoc)) {
    return 'UNISOC/Spreadtrum USB device detected. Firmware and download tools are service-channel assets; use the '
        'OEM service channel for recovery.';
  }
  return 'USB device detected, but no standard Android interface was recognized. Try a known-good data cable, '
      're-plug the phone and check the phone screen for a USB mode prompt.';
}

// --------------------------------------------------------------------------- ADB helpers

class AdbBanner {
  const AdbBanner({required this.connectionType, required this.properties});

  /// `device`, `unauthorized`, `offline`, `authorizing`, `recovery`, `sideload`, `bootloader`...
  final String connectionType;
  final Map<String, String> properties;

  /// ADB banner features (e.g. `shell_v2`, `cmd`, `stat_v2`).
  List<String> get features => (properties['features'] ?? '')
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
}

/// Parses the ASCII payload of an ADB `CNXN` packet, e.g.
/// `device::ro.product.name=oriole;ro.product.model=Pixel 6;features=shell_v2,cmd`.
AdbBanner parseAdbBanner(String rawPayload) {
  final payload = rawPayload.replaceAll('\u0000', '').trim();
  final firstColon = payload.indexOf(':');
  if (firstColon < 0) {
    return AdbBanner(connectionType: payload, properties: const {});
  }
  final type = payload.substring(0, firstColon);
  var rest = payload.substring(firstColon + 1);
  if (rest.startsWith(':')) rest = rest.substring(1);
  final props = <String, String>{};
  for (final part in rest.split(';')) {
    final idx = part.indexOf('=');
    if (idx <= 0) continue;
    props[part.substring(0, idx).trim()] = part.substring(idx + 1);
  }
  return AdbBanner(connectionType: type, properties: props);
}

final RegExp _getpropLine = RegExp(r'^\[([^\]]+)\]:\s*\[(.*)\]\s*$');

/// Parses the stdout of an `adb shell getprop` dump into a key/value map.
Map<String, String> parseGetpropDump(String output) {
  final result = <String, String>{};
  for (final line in output.split(RegExp(r'\r?\n'))) {
    final m = _getpropLine.firstMatch(line.trim());
    if (m != null) result[m.group(1)!] = m.group(2)!;
  }
  return result;
}

/// Extracts the SoC hints the app understands from a getprop map.
Map<String, String?> deriveHardwareHints(Map<String, String> props) {
  String? pick(List<String> keys) {
    for (final k in keys) {
      final v = props[k]?.trim();
      if (v != null && v.isNotEmpty && v != 'unknown') return v;
    }
    return null;
  }

  return {
    'manufacturer':
        pick(['ro.product.manufacturer', 'ro.product.vendor.manufacturer']),
    'model': pick([
      'ro.product.model',
      'ro.product.vendor.model',
      'ro.product.odm.model'
    ]),
    'device': pick(['ro.product.device', 'ro.product.vendor.device']),
    'androidVersion': pick(['ro.build.version.release']),
    'sdk': pick(['ro.build.version.sdk']),
    'buildId': pick(['ro.build.id', 'ro.build.display.id']),
    'fingerprint': pick(['ro.build.fingerprint']),
    'socManufacturer': pick(['ro.soc.manufacturer', 'ro.hardware.chipname']),
    'socModel': pick(['ro.soc.model']),
    'boardPlatform': pick(['ro.board.platform']),
    'cpuAbi': pick(['ro.product.cpu.abi']),
    'serial': pick(['ro.serialno', 'ro.boot.serialno']),
    'bootloader': pick(['ro.bootloader']),
    'securityPatch': pick(['ro.build.version.security_patch']),
  };
}

/// Property keys requested from the device after the ADB shell channel opens.
const List<String> kAdbProbeKeys = [
  'ro.product.manufacturer',
  'ro.product.model',
  'ro.product.device',
  'ro.build.version.release',
  'ro.build.version.sdk',
  'ro.build.id',
  'ro.build.fingerprint',
  'ro.soc.manufacturer',
  'ro.soc.model',
  'ro.board.platform',
  'ro.product.cpu.abi',
  'ro.serialno',
  'ro.bootloader',
  'ro.build.version.security_patch',
];
