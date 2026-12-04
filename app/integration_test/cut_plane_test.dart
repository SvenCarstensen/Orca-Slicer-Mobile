import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'interactive plane draft feeds native oblique cut and one project undo',
    (tester) async {
      final c = StudioController();
      await c.initialize();
      await c.geometryAction('cube', size: 28, height: 24);
      final original = c.selection!;
      await tester.pumpWidget(PlateStudioApp(controller: c));
      c.beginCut();
      await tester.pumpAndSettle();
      final p = c.cutPlane!;
      // Same centered viewport coordinates and version check as a native grip release.
      expect(
        c.updateCutPlane(
          p.id,
          p.revision,
          p.version,
          [0, 0, 13],
          [.2, -.1, 1],
          viewportCoordinates: true,
          options: {
            'connectorType': 'dovetail',
            'dovetailWidth': 6.0,
            'dovetailDepth': 4.0,
            'layFlat': true,
          },
        ),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(c.objects.single, same(original));
      await c.applyCut();
      await tester.pumpAndSettle();
      expect(c.error, isNull);
      expect(c.cutPlane, isNull);
      expect(c.objects.length, 2);
      c.arrange();
      await c.slice();
      expect(c.error, isNull);
      expect(c.toolpath!.layers, isNotEmpty);
      c.undo();
      c.undo();
      expect(c.objects.single.mesh, original.mesh);
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
