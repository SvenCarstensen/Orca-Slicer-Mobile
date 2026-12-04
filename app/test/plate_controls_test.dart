import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/main.dart';
import 'package:plate_studio/platform/model_viewport.dart';
import 'package:plate_studio/domain/object_transform.dart';

Future<StudioController> prepare(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1032, 834);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final c = StudioController();
  await tester.runAsync(c.initialize);
  c.demo();
  c.duplicate();
  await tester.pumpWidget(PlateStudioApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

Future<void> openMenu(WidgetTester tester) async {
  // The native test checks the hit test/hold. Exercise its Flutter callback here.
  tester.widget<ModelViewport>(find.byType(ModelViewport)).onPlateContextMenu!(
    const Offset(1000, 780),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'toolbar selects gizmos without changing the model and keeps numeric entry',
    (tester) async {
      final c = await prepare(tester), revision = c.revision;
      for (final tool in [
        TransformTool.move,
        TransformTool.rotate,
        TransformTool.scale,
      ]) {
        await tester.tap(find.byTooltip(tool.label));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ModelViewport>(find.byType(ModelViewport))
              .transformTool,
          tool,
        );
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byTooltip('Enter transform values'), findsOneWidget);
        expect(c.revision, revision);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byTooltip('Scale'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ModelViewport>(find.byType(ModelViewport)).transformTool,
        TransformTool.none,
      );
      expect(find.byTooltip('Enter transform values'), findsNothing);
    },
  );
  testWidgets(
    'focused rotation fields survive applying and closing the dialog',
    (tester) async {
      final c = await prepare(tester);
      await tester.tap(find.byTooltip('Rotate'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Enter transform values'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'invalid');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.text('Enter valid values.'), findsOneWidget);
      await tester.enterText(fields.at(0), '35,5');
      await tester.enterText(fields.at(1), '25');
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(c.selection!.rotation, [35.5, 25, 0]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
      await openMenu(tester);
      expect(find.text('Auto orient'), findsOneWidget);
    },
  );

  testWidgets(
    'multiple selection enables all gizmos and relative numeric entry',
    (tester) async {
      final c = await prepare(tester);
      await openMenu(tester);
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      final before = List.of(c.objects), ids = c.selectedIds;
      for (final tool in [
        TransformTool.move,
        TransformTool.rotate,
        TransformTool.scale,
      ]) {
        await tester.tap(find.byTooltip(tool.label));
        await tester.pumpAndSettle();
        final viewport = tester.widget<ModelViewport>(
          find.byType(ModelViewport),
        );
        expect(viewport.transformTool, tool);
        expect(viewport.selectedIds, ids);
      }
      await tester.tap(find.byTooltip('Enter transform values'));
      await tester.pumpAndSettle();
      expect(find.text('Scale · 2 objects'), findsOneWidget);
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      for (var i = 0; i < 3; i++) {
        await tester.enterText(fields.at(i), '120');
      }
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(c.selectedIds, ids);
      expect(
        c.objects.every((o) => o.scale.every((v) => (v - 1.2).abs() < .00001)),
        isTrue,
      );
      c.undo();
      expect(c.objects, before);
      final viewport = tester.widget<ModelViewport>(find.byType(ModelViewport));
      expect(
        viewport.onTransform!(ids, TransformTool.move, [5, 6, 7], c.revision),
        isTrue,
      );
      for (var i = 0; i < before.length; i++) {
        expect(c.objects[i].position, [
          for (var k = 0; k < 3; k++) before[i].position[k] + [5, 6, 7][k],
        ]);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'plate context menu stays on screen and actions affect active plate',
    (tester) async {
      final c = await prepare(tester);
      c.addPlate();
      c.demo();
      final other = c.objects.last;
      c.selectPlate(0);
      await tester.pumpAndSettle();
      await openMenu(tester);
      final first = tester.getRect(find.text('Select all'));
      final last = tester.getRect(find.text('Show layer labels'));
      expect(first.left, greaterThanOrEqualTo(0));
      expect(last.right, lessThanOrEqualTo(1032));
      expect(last.bottom, lessThanOrEqualTo(834));
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(c.selectedIds.length, 2);
      await openMenu(tester);
      await tester.tap(find.text('Collapse all'));
      await tester.pumpAndSettle();
      expect(find.text('Calibration-cube.stl'), findsNothing);
      await openMenu(tester);
      await tester.tap(find.text('Expand all'));
      await tester.pumpAndSettle();
      expect(find.text('Calibration-cube.stl'), findsOneWidget);
      await openMenu(tester);
      await tester.tap(find.text('Delete all'));
      await tester.pumpAndSettle();
      expect(c.objects, [other]);
      c.undo();
      expect(c.plateObjects.length, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('side controls and menu share lock and plate settings', (
    tester,
  ) async {
    final c = await prepare(tester);
    await tester.tap(find.byTooltip('Lock build plate'));
    await tester.pumpAndSettle();
    expect(c.plateLocked, isTrue);
    await openMenu(tester);
    final arrange = tester.widget<PopupMenuItem<String>>(
      find.byWidgetPredicate(
        (w) => w is PopupMenuItem<String> && w.value == 'arrange',
      ),
    );
    expect(arrange.enabled, isFalse);
    final orient = tester.widget<PopupMenuItem<String>>(
      find.byWidgetPredicate(
        (w) => w is PopupMenuItem<String> && w.value == 'orient',
      ),
    );
    expect(orient.enabled, isFalse);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(c.plateLocked, isFalse);
    final revision = c.revision;
    await openMenu(tester);
    expect(
      tester
          .widget<PopupMenuItem<String>>(
            find.byWidgetPredicate(
              (w) => w is PopupMenuItem<String> && w.value == 'orient',
            ),
          )
          .enabled,
      isTrue,
    );
    await tester.tap(find.byType(CheckedPopupMenuItem<String>));
    await tester.pumpAndSettle();
    expect(c.showLabels, isTrue);
    expect(
      tester.widget<ModelViewport>(find.byType(ModelViewport)).showLabels,
      isTrue,
    );
    expect(
      c.revision,
      revision,
    ); // display-only toggle retains the sliced result
    await openMenu(tester);
    expect(
      tester
          .widget<CheckedPopupMenuItem<String>>(
            find.byType(CheckedPopupMenuItem<String>),
          )
          .checked,
      isTrue,
    );
    await tester.tap(find.byType(CheckedPopupMenuItem<String>));
    await tester.pumpAndSettle();
    expect(c.showLabels, isFalse);
    await tester.tap(find.byTooltip('Plate settings'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Werkzeugteile',
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(c.plates, ['Werkzeugteile']);
    await openMenu(tester);
    await tester.tap(find.text('Add primitive'));
    await tester.pumpAndSettle();
    expect(find.text('Cube'), findsOneWidget);
    expect(find.text('Sphere'), findsOneWidget);
    expect(find.text('Cylinder'), findsOneWidget);
    await tester.tap(find.text('Cube'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
