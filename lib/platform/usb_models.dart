import '../core/usb_protocol.dart';

int _asInt(dynamic v) => v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;
int? _asIntOrNull(dynamic v) => v == null ? null : _asInt(v);
String? _asStr(dynamic v) {
  final s = v?.toString();
  return (s == null || s.isEmpty) ? null : s;
}

/// Facts about the Android phone running the app.
class SystemInfo {
  const SystemInfo({
    required this.manufacturer,
    required this.model,
    required this.brand,
    required this.androidVersion,
    required this.sdkInt,
    required this.buildId,
    required this.supportedAbis,
    this.batteryLevel,
    this.batteryStatus,
    this.storageTotalBytes,
    this.storageFreeBytes,
    this.platformSupported = true,
  });

  final String manufacturer;
  final String model;
  final String brand;
  final String androidVersion;
  final int sdkInt;
  final String buildId;
  final List<String> supportedAbis;
  final int? batteryLevel;
  final String? batteryStatus;
  final int? storageTotalBytes;
  final int? storageFreeBytes;
  final bool platformSupported;

  factory SystemInfo.unsupported() => const SystemInfo(
        manufacturer: 'Unavailable',
        model: 'Unavailable',
        brand: 'Unavailable',
        androidVersion: '-',
        sdkInt: 0,
        buildId: '-',
        supportedAbis: [],
        platformSupported: false,
      );

  factory SystemInfo.fromMap(Map<dynamic, dynamic> m) => SystemInfo(
        manufacturer: _asStr(m['manufacturer']) ?? 'Unknown',
        model: _asStr(m['model']) ?? 'Unknown',
        brand: _asStr(m['brand']) ?? 'Unknown',
        androidVersion: _asStr(m['androidVersion']) ?? 'Unknown',
        sdkInt: _asInt(m['sdkInt']),
        buildId: _asStr(m['buildId']) ?? 'Unknown',
        supportedAbis: (m['supportedAbis'] is List)
            ? (m['supportedAbis'] as List).map((e) => e.toString()).toList()
            : const [],
        batteryLevel: _asIntOrNull(m['batteryLevel']),
        batteryStatus: _asStr(m['batteryStatus']),
        storageTotalBytes: _asIntOrNull(m['storageTotalBytes']),
        storageFreeBytes: _asIntOrNull(m['storageFreeBytes']),
      );

  String get batteryLabel {
    if (batteryLevel == null) return 'Battery level unavailable';
    return '$batteryLevel%${batteryStatus == null ? '' : ' - $batteryStatus'}';
  }
}

/// A USB device visible to the Android USB host API, enriched with our classification.
class UsbDeviceInfo {
  const UsbDeviceInfo({
    required this.deviceId,
    required this.vendorId,
    required this.productId,
    required this.deviceClass,
    required this.deviceSubclass,
    required this.deviceProtocol,
    this.manufacturerName,
    this.productName,
    this.serial,
    this.permissionGranted = false,
    this.interfaces = const [],
  });

  final int deviceId;
  final int vendorId;
  final int productId;
  final int deviceClass;
  final int deviceSubclass;
  final int deviceProtocol;
  final String? manufacturerName;
  final String? productName;
  final String? serial;
  final bool permissionGranted;
  final List<UsbInterfaceRef> interfaces;

  factory UsbDeviceInfo.fromMap(Map<dynamic, dynamic> m) {
    final rawIfaces = m['interfaces'];
    return UsbDeviceInfo(
      deviceId: _asInt(m['deviceId']),
      vendorId: _asInt(m['vendorId']),
      productId: _asInt(m['productId']),
      deviceClass: _asInt(m['deviceClass']),
      deviceSubclass: _asInt(m['deviceSubclass']),
      deviceProtocol: _asInt(m['deviceProtocol']),
      manufacturerName: _asStr(m['manufacturerName']),
      productName: _asStr(m['productName']),
      serial: _asStr(m['serial']),
      permissionGranted: m['permissionGranted'] == true,
      interfaces: rawIfaces is List
          ? rawIfaces.map(UsbInterfaceRef.fromDynamic).toList()
          : const [],
    );
  }

  UsbClassification get classification => classifyUsbDevice(
        vendorId: vendorId,
        productId: productId,
        interfaces: interfaces
            .map((i) => {
                  'class': i.interfaceClass,
                  'subclass': i.subclass,
                  'protocol': i.protocol,
                })
            .toList(),
      );

  String get displayName {
    final vendor = classification.vendorName ?? manufacturerName;
    final product = productName ?? classification.primaryLabel;
    if (vendor != null && vendor.isNotEmpty) return '$vendor $product';
    return product;
  }

  Map<String, dynamic> get rawUsb => {
        'deviceId': deviceId,
        'vendorId': vendorId,
        'productId': productId,
        'deviceClass': deviceClass,
        'deviceSubclass': deviceSubclass,
        'deviceProtocol': deviceProtocol,
        'manufacturerName': manufacturerName,
        'productName': productName,
        'interfaces': interfaces
            .map((i) => {
                  'class': i.interfaceClass,
                  'subclass': i.subclass,
                  'protocol': i.protocol,
                })
            .toList(),
      };
}

/// Result of the in-app ADB handshake + getprop probe.
class AdbProbeResult {
  const AdbProbeResult({
    required this.ok,
    required this.stage,
    this.banner,
    this.connectionType,
    this.properties = const {},
    this.error,
  });

  final bool ok;

  /// Human-readable stage reached: `permission`, `claim`, `connect`, `auth`, `open`, `read`, `done`.
  final String stage;
  final String? banner;
  final String? connectionType;
  final Map<String, String> properties;
  final String? error;

  factory AdbProbeResult.fromMap(Map<dynamic, dynamic> m) {
    final props = <String, String>{};
    final raw = m['properties'];
    if (raw is Map) {
      raw.forEach((k, v) => props[k.toString()] = v?.toString() ?? '');
    }
    return AdbProbeResult(
      ok: m['ok'] == true,
      stage: _asStr(m['stage']) ?? 'unknown',
      banner: _asStr(m['banner']),
      connectionType: _asStr(m['connectionType']),
      properties: props,
      error: _asStr(m['error']),
    );
  }
}

class UsbException implements Exception {
  UsbException(this.message);
  final String message;
  @override
  String toString() => message;
}
