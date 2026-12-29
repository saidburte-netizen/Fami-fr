/// Central route paths so navigation calls and GoRouter definitions cannot drift apart.
class Routes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const register = '/register';
  static const forgot = '/forgot';

  static const home = '/home';
  static const devices = '/devices';
  static const jobs = '/jobs';
  static const library = '/library';
  static const more = '/more';

  static const processor = '/devices/processor';
  static String processorDetail(String id) => '$processor/$id';
  static String deviceDetail(String id) => '/devices/model/$id';

  static String recovery(String slug) => '/recovery/$slug';
  static String recoverySession(String slug) => '/recovery/$slug/session';
  static String recoveryResult(String sessionId) =>
      '/recovery/result/$sessionId';

  static const jobsHistory = '/jobs/history';
  static String jobDetail(String id) => '/jobs/job/$id';
  static const jobEdit = '/jobs/job-edit';
  static String jobEditFor(
      {String? id,
      String? customerId,
      String? device,
      String? brand,
      String? model,
      String? issue,
      String? diagnosis}) {
    final params = <String, String>{
      if (id != null) 'id': id,
      if (customerId != null) 'customerId': customerId,
      if (device != null && device.isNotEmpty) 'device': device,
      if (brand != null && brand.isNotEmpty) 'brand': brand,
      if (model != null && model.isNotEmpty) 'model': model,
      if (issue != null && issue.isNotEmpty) 'issue': issue,
      if (diagnosis != null && diagnosis.isNotEmpty) 'diagnosis': diagnosis,
    };
    return Uri(path: jobEdit, queryParameters: params.isEmpty ? null : params)
        .toString();
  }

  static const customerEdit = '/jobs/customer-edit';
  static String customerEditFor(String? id) => id == null
      ? customerEdit
      : Uri(path: customerEdit, queryParameters: {'id': id}).toString();

  static const knowledge = '/library/knowledge';
  static const guide = '/library/guide';
  static String guideDetail(String slug) => '$guide/$slug';
  static const firmware = '/library/firmware';
  static String firmwareDetail(String id) => '$firmware/$id';
  static const firmwareEdit = '/library/firmware-edit';
  static String firmwareEditFor({String? id}) => id == null
      ? firmwareEdit
      : Uri(path: firmwareEdit, queryParameters: {'id': id}).toString();
  static const flashing = '/library/flashing';
  static const unlocking = '/library/unlocking';
  static const drivers = '/library/drivers';
  static const faultCodes = '/library/fault-codes';

  static const connectedDevices = '/more/connected';
  static const downloads = '/more/downloads';
  static const downloadEdit = '/more/downloads/edit';
  static String downloadEditFor({String? id}) => id == null
      ? downloadEdit
      : Uri(path: downloadEdit, queryParameters: {'id': id}).toString();
  static const syncCenter = '/more/sync';
  static const settings = '/more/settings';
  static const profile = '/more/profile';
  static const about = '/more/about';
}
