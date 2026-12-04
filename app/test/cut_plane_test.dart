import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/main.dart';
import 'package:plate_studio/domain/object_transform.dart';

void main() {
  test(
    'plane edits preserve meshes, undo and scene revision; stale gestures fail',
    () {
      final c = StudioController()..demo();
      addTearDown(c.dispose);
      final original = c.selection!, revision = c.revision;
      expect(c.beginCut(), isTrue);
      final p = c.cutPlane!;
      expect(
        c.updateCutPlane(
          p.id,
          p.revision,
          p.version,
          [2, -3, 12],
          [0, 1, 1],
          viewportCoordinates: true,
        ),
        isTrue,
      );
      expect(c.cutPlane!.origin, [
        c.printer.bed / 2 + 2,
        c.printer.depth / 2 - 3,
        12,
      ]);
      expect(c.cutPlane!.normal[1], closeTo(1 / math.sqrt(2), .00001));
      expect(c.objects.single, same(original));
      expect(c.revision, revision);
      expect(
        c.updateCutPlane(p.id, p.revision, p.version, p.origin, p.normal),
        isFalse,
      );
      final edited = c.cutPlane!;
      c.resetCutPlane();
      expect(c.cutPlane!.origin, original.transformPivot);
      expect(
        c.updateCutPlane(
          edited.id,
          edited.revision,
          edited.version,
          edited.origin,
          edited.normal,
        ),
        isFalse,
      );
      c.cancelCut();
      c.undo(); // No plane drag or reset added a project undo record.
      expect(c.objects, isEmpty);
    },
  );
  test(
    'plane drafts invalidate on selection, tab, scene and painting changes',
    () {
      final c = StudioController()..demo();
      addTearDown(c.dispose);
      c.beginCut();
      c.duplicate();
      expect(c.cutPlane, isNull);
      c.beginCut();
      c.selectAllOnPlate();
      expect(c.cutPlane, isNull);
      c.select(c.objects.first.id);
      c.beginCut();
      c.setTab(2);
      expect(c.cutPlane, isNull);
      c.beginCut();
      c.configurePaint(tool: 'support');
      expect(c.cutPlane, isNull);
      c.beginCut();
      final old = c.cutPlane!;
      c.cancelCut();
      c.beginCut();
      expect(
        c.updateCutPlane(
          old.id,
          old.revision,
          old.version,
          old.origin,
          old.normal,
        ),
        isFalse,
      );
    },
  );
  test('invalid normals are rejected and outside planes cannot cut', () async {
    final c = StudioController()..demo();
    addTearDown(c.dispose);
    c.beginCut();
    final p = c.cutPlane!;
    expect(
      c.updateCutPlane(p.id, p.revision, p.version, p.origin, [0, 0, 0]),
      isFalse,
    );
    expect(
      c.updateCutPlane(p.id, p.revision, p.version, [
        double.nan,
        0,
        0,
      ], p.normal),
      isFalse,
    );
    c.busy = true;
    expect(
      c.updateCutPlane(p.id, p.revision, p.version, p.origin, p.normal),
      isFalse,
    );
    c.busy = false;
    c.updateCutPlane(p.id, p.revision, p.version, [128, 128, 1000], p.normal);
    expect(c.cutPlane!.intersects, isFalse);
    await c.applyCut();
    expect(c.error, contains('außerhalb'));
    expect(c.objects.length, 1);
  });
  for (final size in [const Size(1210, 834), const Size(834, 1210)]) {
    testWidgets(
      'cut controls and options fit iPad $size without applying a cut',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        final c = StudioController()..demo();
        await tester.pumpWidget(PlateStudioApp(controller: c));
        await tester.ensureVisible(find.byTooltip('Modellwerkzeuge'));
        await tester.tap(find.byTooltip('Modellwerkzeuge'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Erweiterter Schnitt / Steckverbinder'));
        await tester.pumpAndSettle();
        expect(find.text('Ebene verschieben'), findsOneWidget);
        await tester.tap(find.text('Ebene neigen'));
        await tester.pumpAndSettle();
        expect(c.cutPlane!.tool, 'rotate');
        await tester.tap(find.text('Schnittoptionen'));
        await tester.pumpAndSettle();
        final height = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.labelText == 'Höhe der Ebene (mm)',
        );
        // First visible inputs are the plane's X, Y, Z and two inclination angles.
        await tester.enterText(height, '11');
        await tester.tap(find.text('Übernehmen'));
        await tester.pumpAndSettle();
        expect(c.cutPlane!.origin[2], 11);
        expect(c.objects.length, 1);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Abbrechen'));
        await tester.pumpAndSettle();
        expect(c.cutPlane, isNull);
      },
    );
  }
}
