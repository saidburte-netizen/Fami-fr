/// Form validation helpers. Every validator returns null when the value is valid.
class Validators {
  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _imeiTail = RegExp(r'^[0-9]{4}$');
  static final RegExp _hex = RegExp(r'^[0-9a-fA-F]{2,}$');

  static String? required(String? v, [String field = 'This field']) {
    if (v == null || v.trim().isEmpty) return '$field is required';
    return null;
  }

  static String? email(String? v, {bool required = true}) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return required ? 'Email is required' : null;
    if (!_email.hasMatch(s)) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? v, {int minLength = 8}) {
    final s = v ?? '';
    if (s.isEmpty) return 'Password is required';
    if (s.length < minLength) return 'Use at least $minLength characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'[0-9]').hasMatch(s)) {
      return 'Include at least one letter and one number';
    }
    return null;
  }

  static String? name(String? v, [String field = 'Name']) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return '$field is required';
    if (s.length > 120) return '$field is too long';
    return null;
  }

  static String? phone(String? v, {bool required = false}) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return required ? 'Phone is required' : null;
    if (!RegExp(r'^[0-9+\-()\s]{5,24}$').hasMatch(s)) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  static String? imeiTail(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return null;
    if (!_imeiTail.hasMatch(s)) return 'Enter the last 4 digits of the IMEI';
    return null;
  }

  static String? money(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return null;
    final d = double.tryParse(s);
    if (d == null) return 'Enter a number';
    if (d < 0) return 'Must be zero or more';
    if (d > 1000000) return 'Value is too large';
    return null;
  }

  static String? hex(String? v) {
    final s = v?.trim() ?? '';
    if (!_hex.hasMatch(s)) return 'Use hexadecimal characters only';
    return null;
  }

  static String? httpsUrl(String? v, {bool required = true}) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return required ? 'URL is required' : null;
    final uri = Uri.tryParse(s);
    if (uri == null || !uri.hasAuthority) return 'Enter a valid URL';
    if (uri.scheme != 'https') return 'URL must start with https://';
    return null;
  }

  static String? supabaseUrl(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Project URL is required';
    final uri = Uri.tryParse(s);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter a valid URL';
    }
    if (uri.scheme != 'https') return 'URL must start with https://';
    return null;
  }

  static String? checksum(String? v, String? algorithm) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return null;
    final algo = (algorithm ?? '').toUpperCase();
    if (algo.contains('MD5') && !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(s)) {
      return 'MD5 checksums are 32 hex characters';
    }
    if (algo.contains('SHA-256') || algo.contains('SHA256')) {
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(s)) {
        return 'SHA-256 checksums are 64 hex characters';
      }
    }
    return null;
  }
}
