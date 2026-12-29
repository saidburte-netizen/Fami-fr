import 'package:intl/intl.dart';

/// Formatting helpers used across screens.
class Fmt {
  static final DateFormat _dateTime = DateFormat('yyyy-MM-dd HH:mm');
  static final DateFormat _date = DateFormat('yyyy-MM-dd');
  static final DateFormat _time = DateFormat('HH:mm');

  static DateTime? _toLocal(dynamic value) {
    if (value == null) return null;
    final dt = value is DateTime ? value : DateTime.tryParse(value.toString());
    return dt?.toLocal();
  }

  static String dateTime(dynamic value, {String fallback = '-'}) {
    final dt = _toLocal(value);
    return dt == null ? fallback : _dateTime.format(dt);
  }

  static String date(dynamic value, {String fallback = '-'}) {
    final dt = _toLocal(value);
    return dt == null ? fallback : _date.format(dt);
  }

  static String time(dynamic value, {String fallback = '-'}) {
    final dt = _toLocal(value);
    return dt == null ? fallback : _time.format(dt);
  }

  static String relative(dynamic value) {
    final dt = _toLocal(value);
    if (dt == null) return 'never';
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative) return 'just now';
    if (diff.inSeconds < 45) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays < 30) return '${diff.inDays} d ago';
    return _date.format(dt);
  }

  static String bytes(int? value) {
    if (value == null) return '-';
    if (value < 1024) return '$value B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    double v = value / 1024;
    int i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} ${units[i]}';
  }

  static String money(double? value) {
    if (value == null) return '-';
    return '\$${value.toStringAsFixed(2)}';
  }

  static String usbId(int? value) {
    if (value == null) return '----';
    return '0x${value.toRadixString(16).padLeft(4, '0').toUpperCase()}';
  }

  static String titleCase(String input) {
    return input
        .split(RegExp(r'[_\s-]+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  static String initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}
