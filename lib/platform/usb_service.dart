import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'usb_models.dart';

/// Bridge to the Kotlin USB host channel (`com.phonemasterpro.app/usb_host`).
///
/// Everything here is read-only with respect to the connected phone: the app never
/// issues flash, erase, unlock or EDL/BROM commands. The only write-path interaction is
/// the standard ADB authentication handshake needed to run `getprop` for diagnostics.
class UsbService {
  UsbService({MethodChannel? channel})
      : _channel =
            channel ?? const MethodChannel('com.phonemasterpro.app/usb_host');

  final MethodChannel _channel;

  static const MethodChannel defaultChannel =
      MethodChannel('com.phonemasterpro.app/usb_host');

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  Future<SystemInfo> getSystemInfo() async {
    if (!isSupported) return SystemInfo.unsupported();
    try {
      final res =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('getSystemInfo');
      if (res == null) return SystemInfo.unsupported();
      return SystemInfo.fromMap(res);
    } on MissingPluginException {
      return SystemInfo.unsupported();
    } on PlatformException catch (e) {
      throw UsbException(e.message ?? 'Could not read device information.');
    }
  }

  Future<List<UsbDeviceInfo>> listDevices() async {
    if (!isSupported) return const [];
    try {
      final res = await _channel.invokeMethod<List<dynamic>>('listUsbDevices');
      if (res == null) return const [];
      return res.whereType<Map>().map((m) => UsbDeviceInfo.fromMap(m)).toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      throw UsbException(e.message ?? 'Could not enumerate USB devices.');
    }
  }

  Future<bool> requestPermission(int deviceId) async {
    if (!isSupported) return false;
    try {
      final res = await _channel
          .invokeMethod<bool>('requestUsbPermission', {'deviceId': deviceId});
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      throw UsbException(e.message ?? 'USB permission request failed.');
    }
  }

  Future<AdbProbeResult> probeAdb(int deviceId) async {
    if (!isSupported) {
      return const AdbProbeResult(
          ok: false,
          stage: 'unsupported',
          error: 'USB host access is only available in the Android app.');
    }
    try {
      final res = await _channel.invokeMethod<Map<dynamic, dynamic>>(
          'probeAdb', {'deviceId': deviceId});
      if (res == null) {
        return const AdbProbeResult(
            ok: false,
            stage: 'unknown',
            error: 'No response from the USB channel.');
      }
      return AdbProbeResult.fromMap(res);
    } on MissingPluginException {
      return const AdbProbeResult(
          ok: false,
          stage: 'unsupported',
          error: 'USB host channel is not available on this platform.');
    } on PlatformException catch (e) {
      return AdbProbeResult(
          ok: false,
          stage: 'platform_error',
          error: e.message ?? 'ADB probe failed.');
    }
  }
}
