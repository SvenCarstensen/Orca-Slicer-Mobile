import 'dart:convert';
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
  bool lostResult = false;
  setUp(() async {
    calls = [];
    response = {'hits': [], 'total': 0};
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
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CloudController.mobile, (call) async {
          for (final key in ['secure']) {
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
        if (r['operation'] == 'history') {
          if (lostResult) throw StateError('History unavailable');
          return response;
        }
        if (r['operation'] == 'poll') {
          return {'connection': 'connected', 'devices': {}};
        }
        return {};
      },
    );
    await cloud.restore();
    cloud.devices = [device];
    cloud.state = {'connection': 'connected'};
  });
  tearDown(() {
    cloud.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(CloudController.mobile, null);
  });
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

  testWidgets(
    'cloud account is read-only and LAN selection remains available',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final size in [const Size(744, 1133), const Size(1133, 744)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        Map<String, dynamic>? selected;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  CloudPanel(
                    cloud: cloud,
                    onUseLan: (device) => selected = device,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Print via cloud'), findsNothing);
        expect(find.text('Set up cloud printing'), findsNothing);
        expect(find.text('Import slicer files'), findsNothing);
        expect(find.text('Cloud print history'), findsOneWidget);
        await tester.tap(find.text('Use LAN credentials'));
        expect(selected, same(device));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
      await cloud.logout();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CloudPanel(cloud: cloud, onUseLan: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in with Bambu Lab'), findsOneWidget);
      expect(find.text('Set up cloud printing'), findsNothing);
    },
  );
}
