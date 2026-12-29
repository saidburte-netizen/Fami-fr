import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/bootstrap.dart';
import '../data/local/app_database.dart';
import '../data/local/catalog_repository.dart';
import '../data/local/workshop_repository.dart';
import '../data/remote/remote_gateway.dart';
import '../platform/usb_service.dart';

/// Injected in `main()` (and in tests with a temporary database + fake gateway).
final bootstrapProvider = Provider<Bootstrap>((ref) {
  throw UnimplementedError(
      'bootstrapProvider must be overridden in ProviderScope');
});

final databaseProvider =
    Provider<AppDatabase>((ref) => ref.watch(bootstrapProvider).database!);

final catalogRepositoryProvider = Provider<CatalogRepository>(
    (ref) => CatalogRepository(ref.watch(databaseProvider)));

final workshopRepositoryProvider = Provider<WorkshopRepository>(
    (ref) => WorkshopRepository(ref.watch(databaseProvider)));

final usbServiceProvider = Provider<UsbService>((ref) => UsbService());

/// Incremented after the Supabase runtime is re-initialised from Settings.
final supabaseEpochProvider = StateProvider<int>((ref) => 0);

/// Incremented after the user edits the server configuration (even if init failed).
final gatewayRevisionProvider = StateProvider<int>((ref) => 0);

final gatewayProvider = Provider<RemoteGateway>((ref) {
  ref.watch(supabaseEpochProvider);
  ref.watch(gatewayRevisionProvider);
  if (SupabaseRuntime.initialized) {
    return SupabaseGateway(Supabase.instance.client);
  }
  return const UnconfiguredGateway();
});

/// Online/offline signal. Abstracted so widget tests can run without platform channels.
abstract class ConnectivityProbe {
  Future<bool> isOnline();
  Stream<bool> get onChanged;
}

class PlatformConnectivityProbe implements ConnectivityProbe {
  final Connectivity _connectivity = Connectivity();

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async {
    try {
      return _hasNetwork(await _connectivity.checkConnectivity());
    } catch (_) {
      return true; // Plugin unavailable (e.g. tests): assume online and let requests decide.
    }
  }

  @override
  Stream<bool> get onChanged {
    try {
      return _connectivity.onConnectivityChanged.map(_hasNetwork).distinct();
    } catch (_) {
      return const Stream<bool>.empty();
    }
  }
}

final connectivityProbeProvider =
    Provider<ConnectivityProbe>((ref) => PlatformConnectivityProbe());
