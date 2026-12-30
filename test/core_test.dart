import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:phone_master_pro/core/diagnostic_engine.dart';
import 'package:phone_master_pro/core/formatters.dart';
import 'package:phone_master_pro/core/ids.dart';
import 'package:phone_master_pro/core/usb_protocol.dart';
import 'package:phone_master_pro/core/validators.dart';
import 'package:phone_master_pro/data/models/catalog_models.dart';
import 'package:phone_master_pro/data/models/common.dart';
import 'package:phone_master_pro/data/models/workshop_models.dart';
import 'package:phone_master_pro/data/remote/remote_gateway.dart';

import 'helpers.dart';

void main() {
  group('ids', () {
    final uuidV5 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final uuidV4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

    test('deterministic ids are stable and namespaced', () {
      final a = deterministicId('processor', 'Qualcomm Snapdragon 8 Gen 2');
      final b = deterministicId('processor', 'Qualcomm Snapdragon 8 Gen 2');
      final c = deterministicId('processor', 'Qualcomm Snapdragon 8 Gen 3');
      expect(a, b);
      expect(a, isNot(c));
      expect(uuidV5.hasMatch(a), isTrue);
      expect(uuidV4.hasMatch(newId()), isTrue);
      expect(uuidV4.hasMatch('not-a-uuid'), isFalse);
      expect(deterministicId('firmware', 'x'),
          isNot(deterministicId('guide', 'x')));
    });

    test('datetime helpers produce UTC ISO-8601 strings that parse back', () {
      final now = nowIso();
      expect(now.endsWith('Z'), isTrue);
      expect(DateTime.parse(now).isUtc, isTrue);
      expect(isNewer(now, '2000-01-01T00:00:00.000Z'), isTrue);
      expect(isNewer('2000-01-01T00:00:00.000Z', now), isFalse);
      expect(isNewer(null, '2000-01-01T00:00:00.000Z'), isFalse);
      expect(isNewer('2001-01-01T00:00:00.000Z', null), isTrue);
    });
  });

  group('validators', () {
    test('email', () {
      expect(Validators.email('tech@example.com'), isNull);
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('', required: false), isNull);
      expect(Validators.email('bad@'), isNotNull);
    });

    test('password requires 8+ chars with a letter and a number', () {
      expect(Validators.password('abcd1234'), isNull);
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('abcdefgh'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
    });

    test('phone, imei tail, money and checksum', () {
      expect(Validators.phone(''), isNull);
      expect(Validators.phone('', required: true), isNotNull);
      expect(Validators.phone('+91 98765 43210'), isNull);
      expect(Validators.phone('abc'), isNotNull);
      expect(Validators.imeiTail(''), isNull);
      expect(Validators.imeiTail('4821'), isNull);
      expect(Validators.imeiTail('12'), isNotNull);
      expect(Validators.imeiTail('12a4'), isNotNull);
      expect(Validators.money(''), isNull);
      expect(Validators.money('125.50'), isNull);
      expect(Validators.money('-5'), isNotNull);
      expect(Validators.money('abc'), isNotNull);
    });

    test('supabase url must be an https project url', () {
      expect(Validators.supabaseUrl('https://abc.supabase.co'), isNull);
      expect(Validators.supabaseUrl('http://abc.supabase.co'), isNotNull);
      expect(Validators.supabaseUrl(''), isNotNull);
      expect(Validators.supabaseUrl('not a url'), isNotNull);
    });

    test('https url and checksum helpers', () {
      expect(
          Validators.httpsUrl('https://example.com/a', required: true), isNull);
      expect(Validators.httpsUrl('http://example.com/a', required: true),
          isNotNull);
      expect(Validators.httpsUrl('', required: false), isNull);
      expect(Validators.checksum('', 'SHA-256'), isNull);
      expect(Validators.checksum('a' * 64, 'SHA-256'), isNull);
      expect(Validators.checksum('abc', 'SHA-256'), isNotNull);
    });
  });

  group('formatters', () {
    test('money, bytes and initials', () {
      expect(Fmt.money(12.5), '\$12.50');
      expect(Fmt.money(null), '-');
      expect(Fmt.bytes(0), '0 B');
      expect(Fmt.bytes(1536), '1.5 KB');
      expect(Fmt.bytes(null), '-');
      expect(Fmt.initials('Said Burte'), 'SB');
      expect(Fmt.initials('  '), '?');
      expect(Fmt.usbId(0x05c6), '0x05C6');
    });
  });

  group('diagnostic engine safety', () {
    test(
        'every bundled procedure is well formed and gates flashing behind the checkpoint',
        () {
      final seed = loadSeedJson();
      final procedures =
          (seed['diagnostic_procedures'] as List).cast<Map<String, dynamic>>();
      expect(procedures, isNotEmpty);
      for (final raw in procedures) {
        final p = DiagnosticProcedure.fromMap(raw);
        final engine = DiagnosticEngine(p.decisionTree);
        expect(engine.validate(), isEmpty, reason: 'procedure ${p.slug}');
        expect(
            p.decisionTree.nodes[p.decisionTree.start]?.checkpoint, isNotNull,
            reason: 'procedure ${p.slug} must start at a safety checkpoint');
        expect(
            engine.safeFlashOutcomes().isNotEmpty ||
                p.decisionTree.nodes.values.every((n) => !n.requiresFlash),
            isTrue,
            reason:
                'procedure ${p.slug} declares flash outcomes that are unreachable');
      }
    });

    test('a flash outcome reachable without a checkpoint is rejected', () {
      const tree = DecisionTree(
        start: 'start',
        nodes: {
          'start': DecisionNode(
            id: 'start',
            type: 'question',
            text: 'Try flashing?',
            options: [DecisionOption(label: 'Yes', next: 'flash')],
          ),
          'flash': DecisionNode(
              id: 'flash',
              type: 'outcome',
              title: 'Flash it',
              requiresFlash: true),
        },
      );
      final engine = DiagnosticEngine(tree);
      expect(engine.structuralProblems(), isEmpty);
      expect(engine.unsafeFlashOutcomes(), {'flash'});
      expect(engine.validate().single, contains('flash'));
    });

    test('a checkpoint on the path makes the same flash outcome safe', () {
      const tree = DecisionTree(
        start: 'start',
        nodes: {
          'start': DecisionNode(
            id: 'start',
            type: 'question',
            text: 'Checks done?',
            checkpoint: 'basic_checks',
            options: [
              DecisionOption(label: 'Yes', next: 'q1'),
              DecisionOption(label: 'No', next: 'basics'),
            ],
          ),
          'q1': DecisionNode(
              id: 'q1',
              type: 'question',
              text: 'Still stuck?',
              options: [DecisionOption(label: 'Yes', next: 'flash')]),
          'basics': DecisionNode(
              id: 'basics', type: 'outcome', title: 'Do basic checks'),
          'flash': DecisionNode(
              id: 'flash',
              type: 'outcome',
              title: 'Flash it',
              requiresFlash: true),
        },
      );
      final engine = DiagnosticEngine(tree);
      expect(engine.validate(), isEmpty);
      expect(engine.safeFlashOutcomes(), {'flash'});
    });

    test(
        'structural problems: unknown target, cycle, empty options, missing title',
        () {
      const tree = DecisionTree(
        start: 'a',
        nodes: {
          'a': DecisionNode(id: 'a', type: 'question', options: [
            DecisionOption(label: 'x', next: 'missing'),
            DecisionOption(label: 'y', next: 'b')
          ]),
          'b': DecisionNode(
              id: 'b',
              type: 'question',
              checkpoint: 'c',
              options: [DecisionOption(label: 'back', next: 'a')]),
          'c': DecisionNode(id: 'c', type: 'outcome'),
          'd': DecisionNode(id: 'd', type: 'question'),
        },
      );
      final problems = DiagnosticEngine(tree).structuralProblems();
      expect(problems.any((p) => p.contains('unknown node "missing"')), isTrue);
      expect(problems.any((p) => p.contains('Cycle detected')), isTrue);
    });
  });

  group('USB / ADB protocol helpers', () {
    test(
        'Qualcomm EDL and MediaTek BROM are recognised as restricted service modes',
        () {
      final edl = classifyUsbDevice(
          vendorId: 0x05C6, productId: 0x9008, interfaces: const []);
      expect(edl.kinds, contains(UsbConnectionKind.edl));
      expect(edl.isRestrictedMode, isTrue);
      expect(edl.canProbeAdb, isFalse);
      expect(edl.guidance.toLowerCase(), contains('edl'));

      final brom = classifyUsbDevice(
          vendorId: 0x0E8D, productId: 0x0003, interfaces: const []);
      expect(brom.kinds, contains(UsbConnectionKind.mediatekBrom));
      expect(brom.isRestrictedMode, isTrue);
      expect(brom.canProbeAdb, isFalse);
    });

    test('ADB interface, fastboot, MTP and composite devices', () {
      final adb = classifyUsbDevice(
          vendorId: 0x18D1,
          productId: 0x4EE7,
          interfaces: const [
            {'class': 0xFF, 'subclass': 0x42, 'protocol': 0x01},
          ]);
      expect(adb.kinds, contains(UsbConnectionKind.adb));
      expect(adb.canProbeAdb, isTrue);
      expect(adb.isRestrictedMode, isFalse);
      expect(adb.vendorName, 'Google');

      final fastboot = classifyUsbDevice(
          vendorId: 0x18D1,
          productId: 0x4EE0,
          interfaces: const [
            {'class': 0xFF, 'subclass': 0x42, 'protocol': 0x03},
          ]);
      expect(fastboot.kinds, contains(UsbConnectionKind.fastboot));
      expect(fastboot.canProbeAdb, isFalse);

      final composite = classifyUsbDevice(
          vendorId: 0x04E8,
          productId: 0x6860,
          interfaces: const [
            {'class': 0x06, 'subclass': 0x01, 'protocol': 0x01},
            {'class': 0xFF, 'subclass': 0x42, 'protocol': 0x01},
          ]);
      expect(composite.kinds,
          containsAll([UsbConnectionKind.mtp, UsbConnectionKind.adb]));
      expect(composite.canProbeAdb, isTrue);
    });

    test('unknown vendor-only device without a known interface class', () {
      final unknown = classifyUsbDevice(
          vendorId: 0x1234, productId: 0x5678, interfaces: const []);
      expect(unknown.kinds, [UsbConnectionKind.unknown]);
      expect(unknown.canProbeAdb, isFalse);
    });

    test('parseGetpropDump and hardware hints', () {
      const dump = '[ro.product.brand]: [Google]\r\n'
          '[ro.product.model]: [Pixel 6]\r\n'
          '[ro.build.version.release]: [14]\r\n'
          '[ro.build.version.sdk]: [34]\r\n'
          '[ro.build.id]: [AP2A.240605.024]\r\n'
          '[ro.soc.manufacturer]: [Google]\r\n'
          '[ro.soc.model]: [Tensor G1]\r\n'
          '[ro.boot.hardware]: [oriole]\r\n'
          'malformed line without brackets\r\n';
      final props = parseGetpropDump(dump);
      expect(props['ro.product.model'], 'Pixel 6');
      expect(props['ro.soc.model'], 'Tensor G1');
      expect(props.containsKey('malformed'), isFalse);
      final hints = deriveHardwareHints(props);
      expect(hints['model'], 'Pixel 6');
      expect(hints['androidVersion'], '14');
      expect(hints['sdk'], '34');
      expect(hints['buildId'], 'AP2A.240605.024');
      expect(hints['socModel'], 'Tensor G1');
      expect(hints['manufacturer'], isNull);
    });

    test('ADB banner parsing', () {
      final ok = parseAdbBanner(
          'device::ro.product.name=oriole;ro.product.model=Pixel 6;features=shell_v2,cmd');
      expect(ok.connectionType, 'device');
      expect(ok.properties['ro.product.name'], 'oriole');
      expect(ok.properties['ro.product.model'], 'Pixel 6');
      expect(ok.features, ['shell_v2', 'cmd']);
      final unauth = parseAdbBanner('unauthorized::');
      expect(unauth.connectionType, 'unauthorized');
    });
  });

  group('download tracker model', () {
    test('kinds and statuses match the SQL check constraints', () {
      final sql = File('supabase/migrations/20261228000100_schema.sql')
          .readAsStringSync();
      final downloads = sql.substring(
          sql.indexOf('create table public.downloads'),
          sql.indexOf('create table public.favorites'));
      Set<String> allowed(String column) {
        final m = RegExp(
                '$column text not null .*?check \\($column in \\(([^)]*)\\)\\)')
            .firstMatch(downloads);
        expect(m, isNotNull, reason: 'check constraint for downloads.$column');
        return RegExp(r"'([a-z_]+)'")
            .allMatches(m!.group(1)!)
            .map((e) => e.group(1)!)
            .toSet();
      }

      expect(kDownloadKinds.map((e) => e.value).toSet(), allowed('kind'));
      expect(kDownloadStatuses.map((e) => e.value).toSet(), allowed('status'));
    });

    test('fromMap falls back on values the database would reject', () {
      final bad = DownloadRecord.fromMap({
        'id': 'dl-1',
        'user_id': 'u-1',
        'kind': 'firmware_record',
        'title': 'Old local row',
        'status': 'saved_for_workstation',
      });
      expect(bad.kind, 'guide');
      expect(bad.status, 'queued');

      final ok = DownloadRecord.fromMap({
        'id': 'dl-2',
        'user_id': 'u-1',
        'kind': 'firmware',
        'title': 'Pixel 6 firmware',
        'status': 'verifying',
        'checksum_verified': 0,
      });
      expect(ok.kind, 'firmware');
      expect(ok.status, 'verifying');
      expect(ok.checksumVerified, isFalse);
      expect(downloadKindLabel('firmware'), 'Firmware package');
      expect(downloadStatusLabel('verifying'), 'Checking checksum');
    });

    test('copyWith records a mismatch and can clear the checksum result', () {
      final base = DownloadRecord(
        id: 'dl-3',
        userId: 'u-1',
        kind: 'document',
        title: 'Schematic',
        checksum: 'abc',
        checksumAlgorithm: 'MD5',
        createdAt: '2026-01-01T00:00:00.000Z',
        updatedAt: '2026-01-01T00:00:00.000Z',
      );
      final matched = base.copyWith(checksumVerified: true, dirty: true);
      expect(matched.checksumVerified, isTrue);
      final mismatch = matched.copyWith(checksumVerified: false);
      expect(mismatch.checksumVerified, isFalse);
      expect(mismatch.checksum, 'abc');
      final cleared = mismatch.copyWith(clearChecksumVerified: true);
      expect(cleared.checksumVerified, isNull);
      final untouched = cleared.copyWith(updatedAt: '2026-02-01T00:00:00.000Z');
      expect(untouched.checksumVerified, isNull);
      expect(untouched.checksum, 'abc');
    });
  });

  group('remote error type', () {
    test('RemoteException exposes a user-presentable message', () {
      final e = RemoteException('Nope');
      expect(e.toString(), 'Nope');
    });

    test(
        'auth errors become clear messages about missing accounts and failures',
        () {
      // Wrong password and unknown account share one non-enumerating message that
      // explains accounts are created by the project administrator.
      for (final raw in [
        'Invalid login credentials',
        'invalid_credentials',
        'User not found',
        'user_not_found: no account for this email',
      ]) {
        final msg = authErrorMessage(raw);
        expect(msg, contains('no account exists for this email'), reason: raw);
        expect(msg, contains('incorrect'), reason: raw);
        expect(msg, contains('project administrator'), reason: raw);
      }

      expect(
          authErrorMessage('Email not confirmed'), contains('not confirmed'));
      expect(
          authErrorMessage('Unable to validate email address: invalid format'),
          contains('valid email'));
      expect(authErrorMessage('Email rate limit exceeded'),
          contains('Too many attempts'));
      expect(authErrorMessage('Failed host lookup: example.supabase.co'),
          contains('No connection to the server'));
      expect(authErrorMessage('SocketException: Connection reset'),
          contains('No connection to the server'));

      // Unknown and empty messages still produce something presentable.
      expect(authErrorMessage('Something unexpected'), 'Something unexpected');
      expect(authErrorMessage('   '), contains('Authentication failed'));
    });
  });
}
