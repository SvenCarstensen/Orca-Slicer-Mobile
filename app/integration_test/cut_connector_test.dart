import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/domain/cut_plane.dart';
import 'package:plate_studio/domain/scene.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'drying_dovetail_test.dart' show closed;

List<List<double>> localVertices(SceneObject o, CutPlaneDraft p) {
  final vertices = o.transformed(), u = p.axisU, v = p.axisV;
  return [
    for (var i = 0; i < vertices.length; i += 3)
      [
        for (final axis in [u, v, p.normal])
          List.generate(
            3,
            (k) => (vertices[i + k] - p.origin[k]) * axis[k],
          ).reduce((a, b) => a + b),
      ],
  ];
}

void move(StudioController c, int i, List<double> xy, [double angle = 0]) {
  final p = c.cutPlane!;
  expect(
    c.updateCutConnector({
      'id': p.id,
      'revision': p.revision,
      'version': p.version,
      'kind': p.connectorType,
      'index': i,
      'position': xy,
      'direction': angle,
    }),
    true,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'two moved pins produce sockets at their preview UV coordinates on a tilted plane',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      await c.geometryAction('cube', size: 40, height: 24);
      final original = c.selection!;
      c.beginCut();
      var p = c.cutPlane!;
      c.updateCutPlane(p.id, p.revision, p.version, p.origin, [.2, .1, 1]);
      c.setCutConnectorType('dowel');
      move(c, 0, [-7, 2]);
      c.addCutConnector();
      move(c, 1, [6, -3]);
      p = c.cutPlane!;
      expect(p.connectorIssue, isNull);
      await c.applyCut();
      expect(c.error, isNull);
      expect(c.objects.length, 4);
      for (final o in c.objects.take(2)) {
        closed(o);
        final vertices = localVertices(o, p);
        for (final xy in p.connectorPositions) {
          final ring = vertices.where(
            (v) =>
                ((v[0] - xy[0]) * (v[0] - xy[0]) +
                            (v[1] - xy[1]) * (v[1] - xy[1]) -
                            2.1 * 2.1)
                        .abs() <
                    .02 &&
                v[2].abs() < 4.01,
          );
          expect(
            ring.length,
            greaterThan(30),
            reason: 'Socket must be at the dragged position',
          );
        }
      }
      c.arrange();
      // Tilted surfaces may have no printable first-layer extrusion in Orca.
      c.setSetting('enable_support', '1');
      await c.slice();
      expect(c.error, isNull);
      expect(c.toolpath!.layers, isNotEmpty);
      c.undo(); // Support setting.
      c.undo(); // Arrangement.
      c.undo(); // Cut and connectors.
      expect(c.objects.single.mesh, original.mesh);
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
  testWidgets(
    'moved and rotated dovetail uses the same frame and keeps closed sliceable halves',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      await c.geometryAction('cube', size: 32, height: 24);
      c.beginCut();
      var p = c.cutPlane!;
      c.updateCutPlane(p.id, p.revision, p.version, p.origin, [.15, -.1, 1]);
      c.setCutConnectorType('dovetail');
      move(c, 0, [3, -2], 25);
      p = c.cutPlane!;
      await c.applyCut();
      expect(c.error, isNull);
      expect(c.objects.length, 2);
      for (final o in c.objects) {
        closed(o);
      }
      final angle = 25 * math.pi / 180;
      final edge = localVertices(c.objects.first, p).where((v) {
        final across =
            (v[0] - 3) * math.cos(angle) + (v[1] + 2) * math.sin(angle);
        return (v[2] - 2).abs() < .005 && (across.abs() - 2).abs() < .005;
      });
      expect(
        edge.length,
        greaterThan(1),
        reason: 'Narrow edge follows translated and rotated guide',
      );
      c.arrange();
      // Tilted surfaces may have no printable first-layer extrusion in Orca.
      c.setSetting('enable_support', '1');
      await c.slice();
      expect(c.error, isNull);
      expect(c.toolpath!.layers, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
  testWidgets(
    'native cut rejects intersecting sockets, incomplete engagement and invalid axes atomically',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      await c.geometryAction('cube', size: 40, height: 24);
      c.beginCut();
      final p = c.cutPlane!, original = c.selection!;
      for (final extra in [
        {
          'connectorPositions': [
            [-1, 0],
            [1, 0],
          ],
        },
        {
          'connectorPositions': [
            [19, 0],
          ],
        },
        {
          'planeXAxis': [0, 0, 1],
        },
      ]) {
        await c.geometryAction(
          'cut',
          options: {
            'origin': p.origin,
            'normal': p.normal,
            'connectorType': 'dowel',
            'connectorDiameter': 4.0,
            'connectorDepth': 4.0,
            'connectorClearance': .2,
            ...extra,
          },
        );
        expect(c.error, isNotNull);
        expect(c.objects.single, same(original));
      }
    },
  );
}
