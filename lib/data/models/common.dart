/// Small conversion helpers shared by all models.
library;

import 'dart:convert';

String nowIso() => DateTime.now().toUtc().toIso8601String();

String iso(DateTime d) => d.toUtc().toIso8601String();

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v.toUtc();
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toUtc();
}

String asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  if (v is String) return v;
  return v.toString();
}

String? asStringOrNull(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int? asIntOrNull(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is bool) return v ? 1 : 0;
  return int.tryParse(v.toString());
}

int asInt(dynamic v, [int fallback = 0]) => asIntOrNull(v) ?? fallback;

double? asDoubleOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

bool asBool(dynamic v, [bool fallback = false]) {
  if (v == null) return fallback;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().toLowerCase();
  return s == 'true' || s == '1' || s == 't';
}

/// Decodes a JSON column stored as TEXT in SQLite (or already decoded in memory).
dynamic decodeJson(dynamic v, [dynamic fallback]) {
  if (v == null) return fallback;
  if (v is String) {
    if (v.isEmpty) return fallback;
    try {
      return jsonDecode(v) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }
  return v;
}

List<String> asStringList(dynamic v) {
  final decoded = decodeJson(v, const []);
  if (decoded is List) return decoded.map((e) => e.toString()).toList();
  return const [];
}

List<Map<String, dynamic>> asMapList(dynamic v) {
  final decoded = decodeJson(v, const []);
  if (decoded is List) {
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  return const [];
}

Map<String, dynamic> asMap(dynamic v) {
  final decoded = decodeJson(v, const <String, dynamic>{});
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  return <String, dynamic>{};
}

String encodeJson(dynamic v) => jsonEncode(v);

/// Newer-than comparison used by the sync conflict resolver (last write wins).
bool isNewer(String? candidate, String? incumbent) {
  final c = parseDate(candidate);
  final i = parseDate(incumbent);
  if (c == null) return false;
  if (i == null) return true;
  return c.isAfter(i);
}
