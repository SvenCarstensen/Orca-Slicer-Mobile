import 'dart:async';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/features/device/cloud_controller.dart';
import 'package:plate_studio/features/device/cloud_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final device = <String, dynamic>{
    'dev_id': 'TEST',
    'dev_product_name': 'P1S',
    'name': 'Werkstatt',
    'online': true,
  };
  late Map<String, String> secure;
  late List<Map<String, Object?>> calls;
  late CloudController cloud;
  Map<String, dynamic> response = {};
  Completer<Map<String, dynamic>>? dispatch;
  bool lostResult = false;
  setUp(() async {
    calls = [];
    response = {'outcome': 'submitted', 'taskId': '123'};
    dispatch = null;
    lostResult = false;
    secure = {
      'secure': jsonEncode({
        'accessToken': 'access-test',
        'refreshToken': 'refresh-test',
        'expiresAt': DateTime.now()
            .add(const Duration(hours: 1))
            .millisecondsSinceEpoch,
        'profile': {'uid': 'TEST-USER', 'name': 'Test'},
      }),
      'signing': jsonEncode({
        'certificate': 'test-cert',
        'privateKey': 'TEST-PRIVATE-KEY',
        'crl': 'test-crl',
      }),
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CloudController.mobile, (call) async {
          for (final key in ['secure', 'signing', 'cloudJob']) {
            if (call.method == '${key}Read') return secure[key];
            if (call.method == '${key}Write') {
              secure[key] = call.arguments as String;
              return null;
            }
            if (call.method == '${key}Delete') {
              secure.remove(key);
              return null;
            }
          }
          throw PlatformException(code: 'unexpected');
        });
    cloud = CloudController(
      request: (r) async {
        calls.add(r);
        if (r['operation'] == 'validateSigning') {
          final valid = (r['signing'] as Map)['certificate'] != 'invalid';
          return {
            'ready': valid,
            'reason': valid ? null : 'Zertifikat ungültig',
          };
        }
        if (r['operation'] == 'history') {
          if (lostResult) throw StateError('History unavailable');
          return response;
        }
        if (r['operation'] == 'print') {
          expect(
            secure['cloudJob'],
            isNotNull,
            reason: 'journal exists before dispatch',
          );
          if (lostResult) throw StateError('lost isolate');
          return dispatch == null ? response : dispatch!.future;
        }
        if (r['operation'] == 'poll') {
          return {'connection': 'connected', 'devices': {}};
        }
        return {};
      },
    );
    await cloud.restore();
    await cloud.restorePrintSettings();
    cloud.devices = [device];
    cloud.state = {'connection': 'connected'};
  });
  tearDown(() {
    cloud.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CloudController.mobile, null);
  });
  Future<void> send() => cloud.sendPrint(
    path: '/test/plate.gcode.3mf',
    name: 'Test job',
    device: device,
    printerModel: 'Bambu Lab P1S',
    amsMapping: [0, 5],
    leveling: true,
  );

  test(
    'history pages and device filter refresh without print signing',
    () async {
      calls.clear();
      response = {
        'hits': [
          {'id': 21, 'title': 'Part', 'status': 2},
        ],
        'total': 45,
      };
      await cloud.loadHistory(device: 'PRINTER', offset: 20);
      expect(cloud.error, isNull);
      expect(cloud.historyOffset, 20);
      expect(cloud.history.single['id'], 21);
      expect(cloud.historyTotal, 45);
      expect(calls.single['operation'], 'history');
      expect(calls.single['deviceId'], 'PRINTER');
      expect(calls.single.containsKey('signing'), isFalse);
      lostResult = true;
      await cloud.loadHistory(offset: 40);
      expect(cloud.error, isNotNull);
      expect(cloud.historyOffset, 20);
      expect(cloud.history.single['id'], 21);
      lostResult = false;
      response = {'hits': [], 'total': 0};
      await cloud.loadHistory(device: 'OTHER');
      expect(cloud.history, isEmpty);
      expect(cloud.historyDevice, 'OTHER');
      expect(cloud.historyOffset, 0);
    },
  );

  test(
    'signed cloud dispatch is guarded against repeat and journals no secrets',
    () async {
      await send();
      await send();
      final prints = calls.where((c) => c['operation'] == 'print').toList();
      expect(prints, hasLength(1));
      expect(prints.single['deviceId'], 'TEST');
      expect(prints.single['amsMapping'], [0, 5]);
      expect(prints.single['signing'], isA<Map>());
      expect(cloud.pendingPrint!['taskId'], '123');
      expect(secure['cloudJob'], isNot(contains('PRIVATE-KEY')));
      expect(secure['cloudJob'], isNot(contains('access-test')));
      await cloud.acknowledgePrint();
      expect(secure.containsKey('cloudJob'), false);
      await send();
      expect(calls.where((c) => c['operation'] == 'print'), hasLength(2));
    },
  );
  test(
    'concurrent taps cause one dispatch and cancel targets its job ID',
    () async {
      dispatch = Completer();
      final first = send();
      while (!calls.any((r) => r['operation'] == 'print')) {
        await Future<void>.delayed(Duration.zero);
      }
      await send();
      await cloud.cancelPrint();
      final sent = calls.singleWhere((r) => r['operation'] == 'print');
      expect(
        calls.singleWhere((r) => r['operation'] == 'cancelPrint')['jobId'],
        sent['jobId'],
      );
      dispatch!.complete({'outcome': 'cancelled', 'reason': 'Abgebrochen'});
      await first;
      expect(cloud.pendingPrint, isNull);
      expect(cloud.printing, false);
      expect(cloud.error, contains('Abgebrochen'));
    },
  );
  test(
    'uncertain network result persists across restore and blocks a second print',
    () async {
      response = {'outcome': 'unknown'};
      await send();
      expect(cloud.printMessage, contains('nicht eindeutig'));
      final restored = CloudController(request: (r) async => {'ready': true});
      await restored.restore();
      await restored.restorePrintSettings();
      expect(restored.pendingPrint!['outcome'], 'unknown');
      expect(
        restored.printBlockReason(device, 'P1S'),
        contains('letzten Cloud-Auftrags'),
      );
      restored.dispose();
    },
  );
  test(
    'lost native result keeps the journal; explicit rejection clears it',
    () async {
      lostResult = true;
      await send();
      expect(cloud.pendingPrint!['outcome'], 'unknown');
      expect(secure['cloudJob'], isNotNull);
      await cloud.acknowledgePrint();
      lostResult = false;
      response = {'outcome': 'failed', 'reason': 'HTTP 403'};
      await send();
      expect(cloud.pendingPrint, isNull);
      expect(cloud.error, contains('403'));
    },
  );
  test(
    'missing keys, wrong device and busy printer block before upload',
    () async {
      cloud.signingStatus = {};
      await send();
      expect(calls.where((r) => r['operation'] == 'print'), isEmpty);
      cloud.signingStatus = {'ready': true};
      expect(
        cloud.printBlockReason({...device, 'dev_product_name': 'A1'}, 'P1S'),
        contains('Druckprofil'),
      );
      expect(
        cloud.printBlockReason({...device, 'online': false}, 'P1S'),
        contains('offline'),
      );
      cloud.state = {
        'devices': {
          'TEST': {
            'print': {'gcode_state': 'RUNNING'},
          },
        },
      };
      expect(
        cloud.printBlockReason(device, 'P1S'),
        contains('laufenden Auftrag'),
      );
      expect(CloudController.normalizedModel('Bambu Lab X1 Carbon'), 'X1C');
    },
  );
  test(
    'credential import validates all files before atomic keychain replacement',
    () async {
      List<XFile> files(String cert) => [
        XFile.fromData(utf8.encode(cert), path: '/slicer_cert.pem'),
        XFile.fromData(utf8.encode('TEST-KEY'), path: '/slicer_key.pem'),
        XFile.fromData(utf8.encode('TEST-CRL'), path: '/slicer_crl.pem'),
      ];
      final previous = secure['signing'];
      await expectLater(
        cloud.storeSigningFiles(files('invalid')),
        throwsStateError,
      );
      expect(secure['signing'], previous);
      await expectLater(
        cloud.storeSigningFiles(files('good').take(2).toList()),
        throwsStateError,
      );
      await cloud.storeSigningFiles(files('good'));
      expect(jsonDecode(secure['signing']!)['certificate'], 'good');
      await cloud.removeSigning();
      expect(secure.containsKey('signing'), false);
      expect(cloud.signingReady, false);
    },
  );
  testWidgets(
    'cloud controls fit portrait and landscape with prerequisite feedback',
    (tester) async {
      for (final size in [const Size(744, 1133), const Size(1133, 744)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        int selected = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: ListView(
                children: [
                  CloudPanel(
                    cloud: cloud,
                    printerModel: 'Bambu Lab P1S',
                    onUseLan: (_) {},
                    onPrint: (_) => selected++,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Über Cloud drucken'));
        expect(selected, 1);
        await tester.tap(find.text('Cloud-Druck einrichten'));
        await tester.pumpAndSettle();
        expect(find.text('Slicer-Dateien importieren'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
