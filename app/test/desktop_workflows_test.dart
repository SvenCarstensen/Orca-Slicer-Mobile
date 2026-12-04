import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/domain/mesh.dart';
import 'package:plate_studio/domain/scene.dart';
import 'package:plate_studio/domain/selection_tools.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/main.dart';
import 'package:plate_studio/platform/model_viewport.dart';
import 'package:plate_studio/services/user_presets.dart';

void main() {
  test('clipboard preserves group metadata across plates, cut and undo', () {
    final c = StudioController();
    addTearDown(c.dispose);
    c.demo();
    c.editObject(rotation: [0, 0, 23], scale: [-1, 2, 1], filament: 2);
    c.setSetting('wall_loops', '5', perObject: true);
    c.setLayerRanges([
      [0, 10, .1],
    ]);
    c.duplicate();
    c.selectAllOnPlate();
    final original = List.of(c.objects);
    c.copySelection();
    c.addPlate();
    c.pasteSelection();
    expect(c.selectedIds.length, 2);
    expect(c.objects.map((o) => o.id).toSet().length, 4);
    for (var i = 0; i < 2; i++) {
      final copy = c.plateObjects[i];
      expect(identical(copy.mesh, original[i].mesh), true);
      expect(copy.rotation, original[i].rotation);
      expect(copy.scale, original[i].scale);
      expect(copy.filament, 2);
      expect(copy.overrides, {'wall_loops': '5'});
      expect(copy.layerRanges, [
        [0, 10, .1],
      ]);
    }
    c.copySelection(cut: true);
    expect(c.plateObjects, isEmpty);
    c.undo();
    expect(c.plateObjects.length, 2);
    c.undo();
    expect(c.plateObjects, isEmpty);
    c.selectPlate(0);
    expect(c.objects, original);
  });

  test(
    'subset selection, group duplicate, align and distribution are undoable',
    () {
      final c = StudioController();
      addTearDown(c.dispose);
      for (final x in [30.0, 90.0, 160.0]) {
        c.demo();
        c.editObject(position: [x, 100, 0]);
      }
      final untouched = c.objects[1];
      c.select(c.objects.first.id);
      c.toggleSelection(c.objects.last.id);
      c.alignSelection(1, 0);
      expect(identical(c.objects[1], untouched), true);
      c.selectAllOnPlate();
      final before = List.of(c.objects);
      c.distributeSelection(0);
      final boxes = c.objects.map((o) => o.bounds).toList();
      expect(
        boxes[1][0] - boxes[0][3],
        closeTo(boxes[2][0] - boxes[1][3], .0001),
      );
      c.undo();
      expect(c.objects, before);
      c.duplicate();
      expect(c.selectedIds.length, 3);
      expect(c.objects.length, 6);
      c.undo();
      expect(c.objects, before);
    },
  );

  test(
    'alignment uses transformed bounds and preserves materials and height data',
    () {
      final mesh = MeshData.demo();
      final items = [
        SceneObject(
          id: 'a',
          name: 'A',
          mesh: mesh,
          position: [20, 20, 0],
          rotation: [0, 0, 45],
        ),
        SceneObject(
          id: 'b',
          name: 'B',
          mesh: mesh,
          position: [100, 80, 4],
          scale: [-2, 1, 1],
          layerProfile: [0, .2, 30, .1],
        ),
      ];
      final next = alignObjects(items, 0, 1);
      expect(next[0].bounds[3], closeTo(next[1].bounds[3], .0001));
      expect(next.last.layerProfile, items.last.layerProfile);
      expect(next.last.scale, items.last.scale);
      expect(() => distributeObjects(items, 0), throwsFormatException);
      expect(items.last.copyWith(rotation: [1, 0, 0]).layerProfile, isEmpty);
      expect(
        items.last.copyWith(position: [40, 30, 4]).layerProfile,
        items.last.layerProfile,
      );
    },
  );

  test(
    'fitting and unit conversion are reversible and scene edits invalidate every slice',
    () {
      final c = StudioController();
      addTearDown(c.dispose);
      c.demo();
      c.scaleSelectionBy(25.4);
      expect(c.selection!.scale, [25.4, 25.4, 25.4]);
      c.scaleSelectionBy(1 / 25.4);
      expect(c.selection!.scale, everyElement(closeTo(1, .000001)));
      c.fitSelection();
      expect(c.placementErrors, isEmpty);
      final b = c.selection!.bounds;
      expect(b[2], closeTo(0, .001));
      c.plateSlices[0] = const PlateSlice('code', 'package', 'preview', 1);
      c.editObject(name: 'Edited');
      expect(c.plateSlices, isEmpty);
      expect(c.printPackage, isNull);
    },
  );

  test(
    'local preset library round trips escaped strings and rejects corrupt replacement',
    () async {
      final dir = await Directory.systemTemp.createTemp('preset-test-');
      addTearDown(() => dir.delete(recursive: true));
      final library = UserPresets(File('${dir.path}/presets.json'));
      expect(await library.read(), isEmpty);
      final entries = <Map<String, dynamic>>[
        {
          'id': 'one',
          'name': 'Test',
          'kind': 'filament',
          'compatible': ['P1S'],
          'config': {
            'filament_start_gcode': ['M117 "Hallo"\n; Test'],
            'filament_flow_ratio': ['0.92'],
          },
          'user': true,
        },
      ];
      await library.write(entries);
      expect(await library.read(), entries);
      await expectLater(
        library.write([...entries, ...entries]),
        throwsFormatException,
      );
      expect(await library.read(), entries);
      expect(
        () => UserPresets.decode('{"version":2,"presets":[]}'),
        throwsFormatException,
      );
      final unsafe = [
        {
          ...entries.first,
          'config': {'post_process': 'script'},
        },
      ];
      expect(
        () => UserPresets.decode(UserPresets.encode(unsafe)),
        throwsFormatException,
      );
    },
  );

  testWidgets('touch subset selection and copy/paste actions are reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1194, 834);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final c = StudioController();
    await tester.runAsync(c.initialize);
    c.demo();
    c.duplicate();
    final first = c.objects.first.id;
    await tester.pumpWidget(PlateStudioApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mehrfachauswahl'));
    await tester.pumpAndSettle();
    tester.widget<ModelViewport>(find.byType(ModelViewport)).onSelect!(first);
    await tester.pumpAndSettle();
    expect(c.selectedIds.length, 2);
    await tester.tap(find.byTooltip('Auswahlwerkzeuge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kopieren'));
    await tester.pumpAndSettle();
    c.addPlate();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Auswahlwerkzeuge'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einfügen'));
    await tester.pumpAndSettle();
    expect(c.plateObjects.length, 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Weitere Slicing-Aktionen'));
    await tester.pumpAndSettle();
    expect(find.text('Alle Platten slicen'), findsOneWidget);
  });
}
