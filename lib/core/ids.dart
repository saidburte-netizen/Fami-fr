import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Random RFC 4122 v4 identifier (safe to generate offline before any sync).
String newId() => _uuid.v4();

/// Deterministic RFC 4122 v5-style identifier derived from [namespace] + [name].
/// Used where the database has a natural unique key (e.g. favorites per user/entity)
/// so two devices converge on the same row id instead of violating the unique constraint.
String deterministicId(String namespace, String name) {
  final nsBytes = utf8.encode('phonemasterpro:$namespace:');
  final hash = sha1.convert([...nsBytes, ...utf8.encode(name)]).bytes;
  final b = List<int>.from(hash.sublist(0, 16));
  b[6] = (b[6] & 0x0f) | 0x50; // version 5
  b[8] = (b[8] & 0x3f) | 0x80; // RFC 4122 variant
  String hex(int start, int end) => b
      .sublist(start, end)
      .map((x) => x.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
