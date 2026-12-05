import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/features/device/cloud_controller.dart';
import 'package:plate_studio/services/workspace_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'removed cloud print and credential operations are unavailable natively',
    (tester) async {
      const cloud = WorkspaceEngine(entry: 'bs_cloud');
      for (final operation in ['print', 'validateSigning', 'cancelPrint']) {
        await expectLater(
          cloud.call({'operation': operation}),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'Unknown cloud operation',
            ),
          ),
        );
      }
      for (final operation in [
        'signingRead',
        'signingWrite',
        'signingDelete',
        'cloudJobRead',
        'cloudJobWrite',
        'cloudJobDelete',
      ]) {
        await expectLater(
          CloudController.mobile.invokeMethod<void>(operation),
          throwsA(isA<MissingPluginException>()),
        );
      }
      expect((await cloud.call({'operation': 'poll'}))['devices'], isA<Map>());
      const lan = WorkspaceEngine(entry: 'bs_network');
      expect(
        (await lan.call({'operation': 'version'}))['name'],
        'Open Bamboo Networking',
      );
    },
  );
}
