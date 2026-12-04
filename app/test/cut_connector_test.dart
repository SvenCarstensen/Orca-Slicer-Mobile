import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/domain/cut_plane.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/main.dart';

Map<String, dynamic> message(
  StudioController c,
  int index,
  List<double> xy, {
  double angle = 0,
}) {
  final p = c.cutPlane!;
  return {
    'id': p.id,
    'revision': p.revision,
    'version': p.version,
    'kind': p.connectorType,
    'index': index,
    'position': xy,
    'direction': angle,
  };
}

void main() {
  test(
    'connector edits preserve geometry, other pins and reject stale releases',
    () {
      final c = StudioController()..demo();
      addTearDown(c.dispose);
      final object = c.selection!, revision = c.revision;
      c.beginCut();
      c.setCutConnectorType('dowel');
      c.addCutConnector();
      final old = message(c, 1, [7, -2]);
      expect(c.updateCutConnector(old), true);
      expect(c.cutPlane!.connectorPositions, [
        [0, 0],
        [7, -2],
      ]);
      expect(c.updateCutConnector(old), false);
      c.selectCutConnector(0);
      expect(c.updateCutConnector(message(c, 0, [-5, 1])), true);
      expect(c.cutPlane!.connectorPositions, [
        [-5, 1],
        [7, -2],
      ]);
      final before = message(c, 0, [1, 1]);
      c.setCutTool('rotate');
      expect(c.updateCutConnector(before), false);
      c.selectCutConnector(1);
      c.removeCutConnector();
      expect(c.cutPlane!.connectorPositions, [
        [-5, 1],
      ]);
      expect(c.revision, revision);
      expect(c.objects.single, same(object));
      c.cancelCut();
      c.undo();
      expect(c.objects, isEmpty);
    },
  );
  test(
    'connector validation covers collision, edge, invalid input and change of type',
    () {
      final c = StudioController()..demo();
      addTearDown(c.dispose);
      c.beginCut();
      c.setCutConnectorType('dowel');
      c.addCutConnector();
      c.updateCutConnector(message(c, 1, [1, 0]));
      expect(c.cutPlane!.connectorIssue, contains('überschneiden'));
      c.updateCutConnector(message(c, 1, [50, 0]));
      expect(c.cutPlane!.connectorIssue, contains('vollständig'));
      for (final extra in [
        {'index': -1},
        {
          'position': [double.nan, 0],
        },
        {'direction': double.infinity},
        {'kind': 'dovetail'},
      ]) {
        expect(
          c.updateCutConnector({
            ...message(c, 1, [7, 0]),
            ...extra,
          }),
          false,
        );
      }
      c.updateCutConnector(message(c, 1, [7, 0]));
      expect(c.cutPlane!.connectorIssue, isNull);
      final stale = message(c, 1, [9, 0]);
      c.setCutConnectorType('dovetail');
      expect(c.updateCutConnector(stale), false);
      c.updateCutConnector(message(c, 0, [2, -3], angle: 35));
      expect(c.cutPlane!.connectorPositions, [
        [2, -3],
      ]);
      expect(c.cutPlane!.value('dovetailDirection', 0), 35);
      c.setCutConnectorType('dowel');
      expect(c.cutPlane!.connectorPositions, [
        [0, 0],
        [7, 0],
      ]);
      c.busy = true;
      expect(c.updateCutConnector(message(c, 0, [1, 1])), false);
    },
  );
  test(
    'UV frame matches explicit expected positions and stays orthogonal when upside down',
    () {
      for (final n in [
        [.6, 0.0, .8],
        [0.0, 0.0, -1.0],
        [.00001, 0.0, -math.sqrt(1 - .00001 * .00001)],
      ]) {
        final p = CutPlaneDraft(
          id: 'a',
          revision: 1,
          version: 1,
          origin: [3, 4, 5],
          normal: n,
          bounds: [-30, -30, -30, 30, 30, 30],
        );
        double dot(List<double> a, List<double> b) =>
            List.generate(3, (i) => a[i] * b[i]).reduce((a, b) => a + b);
        expect(dot(p.axisU, n), closeTo(0, 1e-8));
        expect(dot(p.axisV, n), closeTo(0, 1e-8));
        expect(dot(p.axisU, p.axisU), closeTo(1, 1e-8));
        expect(dot(p.axisV, p.axisV), closeTo(1, 1e-8));
        if (n[2] == .8) {
          final pos = p.connectorWorld([4, 3]);
          expect(pos[0], closeTo(6.2, 1e-8));
          expect(pos[1], closeTo(7, 1e-8));
          expect(pos[2], closeTo(2.6, 1e-8));
        }
      }
    },
  );
  for (final size in [const Size(1210, 834), const Size(834, 1210)]) {
    testWidgets(
      'pin tools fit iPad $size and numeric options preserve the other pins',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final c = StudioController()
          ..demo()
          ..beginCut();
        await tester.pumpWidget(PlateStudioApp(controller: c));
        await tester.tap(find.text('Ohne Verbinder'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Steckstifte').last);
        await tester.pumpAndSettle();
        expect(c.cutPlane!.tool, 'connector');
        await tester.tap(find.byTooltip('Steckstift hinzufügen'));
        await tester.pumpAndSettle();
        final before = c.cutPlane!.connectorPositions;
        await tester.tap(find.text('Schnittoptionen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Übernehmen'));
        await tester.pumpAndSettle();
        expect(c.cutPlane!.connectorPositions, before);
        expect(c.objects.length, 1);
        await tester.tap(find.byTooltip('Ausgewählten Steckstift entfernen'));
        await tester.pumpAndSettle();
        expect(c.cutPlane!.connectorPositions.length, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
