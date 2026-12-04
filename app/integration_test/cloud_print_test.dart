import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/features/device/cloud_controller.dart';
import 'package:plate_studio/features/device/cloud_panel.dart';
import 'package:plate_studio/services/workspace_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native signing validation, device-only keychain and cloud setup UI',
    (tester) async {
      const fixture = String.fromEnvironment('CLOUD_TEST_SIGNING');
      expect(
        fixture,
        isNotEmpty,
        reason:
            'Run scripts/test_cloud_network.py and pass its dart-defines.json',
      );
      final pem = jsonDecode(fixture) as Map<String, dynamic>;
      const native = WorkspaceEngine(entry: 'bs_cloud');
      var result = await native.call({
        'operation': 'validateSigning',
        'signing': pem,
      });
      expect(result['ready'], true);
      expect(result['issuerVerified'], true);
      result = await native.call({
        'operation': 'validateSigning',
        'signing': {...pem, 'privateKey': 'invalid'},
      });
      expect(result['ready'], false);
      final previous = await CloudController.mobile.invokeMethod<String>(
        'signingRead',
      );
      final cloud = CloudController();
      try {
        await cloud.storeSigningFiles([
          XFile.fromData(
            utf8.encode(pem['certificate'] as String),
            path: '/slicer_cert.pem',
          ),
          XFile.fromData(
            utf8.encode(pem['privateKey'] as String),
            path: '/slicer_key.pem',
          ),
          XFile.fromData(
            utf8.encode(pem['crl'] as String),
            path: '/slicer_crl.pem',
          ),
        ]);
        final saved = await CloudController.mobile.invokeMethod<String>(
          'signingRead',
        );
        expect(jsonDecode(saved!)['privateKey'], pem['privateKey']);
        await cloud.restorePrintSettings();
        expect(cloud.signingReady, true);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: ListView(
                children: [CloudPanel(cloud: cloud, onUseLan: (_) {})],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cloud-Druck einrichten'));
        await tester.pumpAndSettle();
        expect(find.text('Slicer-Dateien lokal geprüft'), findsOneWidget);
        expect(find.text('Slicer-Dateien importieren'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await cloud.removeSigning();
        expect(cloud.signingReady, false);
        expect(
          await CloudController.mobile.invokeMethod<String>('signingRead'),
          isNull,
        );
      } finally {
        if (previous != null) {
          await CloudController.mobile.invokeMethod<void>(
            'signingWrite',
            previous,
          );
        } else {
          await CloudController.mobile.invokeMethod<void>('signingDelete');
        }
        await tester.pumpWidget(const SizedBox());
        cloud.dispose();
      }
    },
  );
}
