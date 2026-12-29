import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ids.dart';
import '../core/usb_protocol.dart';
import '../data/models/common.dart';
import '../data/models/workshop_models.dart';
import '../data/remote/remote_gateway.dart' show RemoteException;
import '../platform/usb_models.dart';
import '../platform/usb_service.dart';
import 'auth_controller.dart';
import 'core_providers.dart';
import 'sync_controller.dart';

class ConnectedDevicesState {
  const ConnectedDevicesState({
    this.scanned = false,
    this.scanning = false,
    this.systemInfo,
    this.devices = const [],
    this.error,
    this.busyDeviceId,
    this.probes = const {},
    this.notice,
  });

  final bool scanned;
  final bool scanning;
  final SystemInfo? systemInfo;
  final List<UsbDeviceInfo> devices;
  final String? error;

  /// Device id of an in-flight permission request or ADB probe.
  final int? busyDeviceId;
  final Map<int, AdbProbeResult> probes;
  final String? notice;

  ConnectedDevicesState copyWith({
    bool? scanned,
    bool? scanning,
    SystemInfo? systemInfo,
    List<UsbDeviceInfo>? devices,
    String? error,
    bool clearError = false,
    int? busyDeviceId,
    bool clearBusy = false,
    Map<int, AdbProbeResult>? probes,
    String? notice,
    bool clearNotice = false,
  }) =>
      ConnectedDevicesState(
        scanned: scanned ?? this.scanned,
        scanning: scanning ?? this.scanning,
        systemInfo: systemInfo ?? this.systemInfo,
        devices: devices ?? this.devices,
        error: clearError ? null : (error ?? this.error),
        busyDeviceId: clearBusy ? null : (busyDeviceId ?? this.busyDeviceId),
        probes: probes ?? this.probes,
        notice: clearNotice ? null : (notice ?? this.notice),
      );
}

class ConnectedDevicesController extends StateNotifier<ConnectedDevicesState> {
  ConnectedDevicesController(this._ref) : super(const ConnectedDevicesState());

  final Ref _ref;

  UsbService get _usb => _ref.read(usbServiceProvider);

  Future<void> scan() async {
    if (state.scanning) return;
    state = state.copyWith(scanning: true, clearError: true, clearNotice: true);
    try {
      final info = await _usb.getSystemInfo();
      final devices = await _usb.listDevices();
      if (!mounted) return;
      // Drop stale probe results for devices that were unplugged.
      final ids = devices.map((d) => d.deviceId).toSet();
      final probes = Map<int, AdbProbeResult>.from(state.probes)
        ..removeWhere((k, _) => !ids.contains(k));
      state = state.copyWith(
          scanned: true,
          scanning: false,
          systemInfo: info,
          devices: devices,
          probes: probes);
    } on UsbException catch (e) {
      if (mounted) {
        state =
            state.copyWith(scanned: true, scanning: false, error: e.message);
      }
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
            scanned: true, scanning: false, error: 'USB scan failed: $e');
      }
    }
  }

  /// Requests the Android USB permission dialog for [deviceId]. Returns true when granted.
  Future<bool> grantAccess(int deviceId) async {
    state = state.copyWith(
        busyDeviceId: deviceId, clearError: true, clearNotice: true);
    var granted = false;
    try {
      granted = await _usb.requestPermission(deviceId);
    } on UsbException catch (e) {
      if (mounted) state = state.copyWith(error: e.message);
    } finally {
      if (mounted) state = state.copyWith(clearBusy: true);
    }
    await scan();
    if (!mounted) return granted;
    state = state.copyWith(
      notice: granted
          ? 'USB access granted.'
          : 'USB permission was not granted. Android shows the prompt once per device; reconnect and try again if needed.',
    );
    return granted;
  }

  /// Runs the ADB `getprop` probe and, on success, stores a DeviceConnection record.
  Future<AdbProbeResult?> probe(UsbDeviceInfo device) async {
    if (state.busyDeviceId != null) return null;
    state = state.copyWith(
        busyDeviceId: device.deviceId, clearError: true, clearNotice: true);
    AdbProbeResult result;
    try {
      result = await _usb.probeAdb(device.deviceId);
    } catch (e) {
      result = AdbProbeResult(
          ok: false, stage: 'error', error: 'ADB probe failed: $e');
    }
    final probes = Map<int, AdbProbeResult>.from(state.probes)
      ..[device.deviceId] = result;
    if (mounted) state = state.copyWith(clearBusy: true, probes: probes);
    if (!result.ok) {
      if (mounted) {
        state = state.copyWith(
            error:
                result.error ?? 'ADB probe failed at stage "${result.stage}".');
      }
      return result;
    }
    await _saveConnection(device, result);
    if (mounted) {
      state = state.copyWith(
          notice:
              'ADB probe succeeded. Device facts saved to Connected devices.');
    }
    return result;
  }

  Future<void> _saveConnection(
      UsbDeviceInfo device, AdbProbeResult result) async {
    try {
      final auth = _ref.read(authControllerProvider);
      final hints = deriveHardwareHints(result.properties);
      final manufacturer = hints['manufacturer'] ??
          device.manufacturerName ??
          device.classification.vendorName;
      final model = hints['model'] ?? device.productName;
      final labelParts = [manufacturer, model]
          .where((e) => e != null && e.trim().isNotEmpty)
          .toList();
      final socParts = [
        hints['socManufacturer'],
        hints['socModel'] ?? hints['boardPlatform']
      ].where((e) => e != null && e.trim().isNotEmpty).toList();
      final now = nowIso();
      final classification = device.classification;
      final conn = DeviceConnection(
        id: newId(),
        userId: auth.effectiveUserId,
        deviceLabel:
            labelParts.isNotEmpty ? labelParts.join(' ') : device.displayName,
        vendor: FmtHex.usb(device.vendorId),
        product: FmtHex.usb(device.productId),
        manufacturer: manufacturer,
        model: model,
        codename: hints['device'],
        androidVersion: hints['androidVersion'],
        buildNumber: hints['buildId'],
        processor: socParts.isNotEmpty ? socParts.join(' ') : null,
        connectionTypes: [...classification.labels, 'ADB probe'],
        properties: hints.map((k, v) => MapEntry(k, v ?? '')),
        rawUsb: {
          ...device.rawUsb,
          'banner': result.banner,
          'adbConnectionType': result.connectionType,
        },
        connectedAt: now,
        createdAt: now,
        updatedAt: now,
        dirty: true,
      );
      final repo = _ref.read(workshopRepositoryProvider);
      await repo.saveConnection(conn);
      await repo.addAudit(
        auth.effectiveUserId,
        'device.adb_probe',
        entityType: 'device_connection',
        entityId: conn.id,
        details: {'label': conn.deviceLabel, 'android': conn.androidVersion},
      );
      _ref.read(syncControllerProvider.notifier).refreshPending();
      _ref.read(syncControllerProvider.notifier).scheduleSync();
    } on RemoteException catch (_) {
      // Saving is local-only; remote errors cannot occur here.
    } catch (_) {
      // A failed save must not hide a successful probe result.
    }
  }

  void clearMessages() {
    if (mounted) state = state.copyWith(clearError: true, clearNotice: true);
  }
}

/// Small hex helper kept here to avoid a circular import with formatters in tests.
class FmtHex {
  static String usb(int? value) => value == null
      ? '----'
      : '0x${value.toRadixString(16).padLeft(4, '0').toUpperCase()}';
}

final connectedDevicesControllerProvider =
    StateNotifierProvider<ConnectedDevicesController, ConnectedDevicesState>(
        (ref) => ConnectedDevicesController(ref));
