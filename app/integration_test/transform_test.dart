import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/domain/object_transform.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'gizmo transformations remain editable through native 3MF and slicing',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      expect(c.error, isNull);
      c.demo();
      c.editObject(rotation: [15, 20, 30], scale: [-1.3, .7, 1.8]);
      c.setSetting('wall_loops', '4', perObject: true);
      c.setLayerRanges([
        [0, 5, .12],
      ]);
      for (final (tool, delta) in [
        (TransformTool.move, [7.0, 11.0, 13.0]),
        (TransformTool.rotate, [0.0, 55.0, 0.0]),
        (TransformTool.scale, [1.2, .9, 1.1]),
        (TransformTool.scale, [1.25, 1.25, 1.25]),
      ]) {
        final before = c.selection!;
        expect(c.transformObject(before.id, tool, delta, c.revision), isTrue);
        final after = c.selection!;
        expect(after.mesh, same(before.mesh));
        c.undo();
        expect(c.selection, same(before));
        c.redo();
        expect(c.selection, same(after));
      }
      final transformed = c.selection!;
      final path = await c.saveProject();
      expect(c.error, isNull);
      expect(path, isNotNull);
      c.newProject();
      await c.importFiles([XFile(path!)]);
      expect(c.error, isNull);
      final imported = c.objects.single;
      expect(imported.position, transformed.position);
      expect(imported.rotation, transformed.rotation);
      expect(imported.scale, transformed.scale);
      expect(imported.overrides, transformed.overrides);
      expect(imported.layerRanges, transformed.layerRanges);
      final before = transformed.transformed(), after = imported.transformed();
      expect(after.length, before.length);
      for (var i = 0; i < before.length; i++) {
        expect(after[i], closeTo(before[i], .001));
      }
      c.select(imported.id);
      c.ground();
      expect(c.placementErrors, isEmpty);
      await c.slice();
      expect(c.error, contains('empty first layer'));
      // Tilted surfaces may have no printable first-layer extrusion in Orca.
      c.setSetting('enable_support', '1');
      c.setSetting('support_type', 'normal(auto)');
      c.setSetting('support_style', 'default');
      await c.slice();
      expect(c.error, isNull);
      expect(c.output, isNotNull);
      expect(await File(c.output!).length(), greaterThan(1000));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
  testWidgets(
    'group transforms preserve world geometry and settings through native 3MF and slicing',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      expect(c.error, isNull);
      c.demo();
      c.editObject(
        position: [65, 80, 20],
        rotation: [15, 20, 30],
        scale: [-1.3, .7, 1.1],
      );
      c.setSetting('wall_loops', '4', perObject: true);
      c.setLayerRanges([
        [0, 5, .12],
      ]);
      c.duplicate();
      c.editObject(position: [155, 140, 20], rotation: [0, 90, 0]);
      c.selectAllOnPlate();
      final ids = c.selectedIds;
      for (final (tool, delta) in [
        (TransformTool.move, [5.0, 7.0, 3.0]),
        (TransformTool.rotate, [0.0, 0.0, 25.0]),
        (TransformTool.scale, [1.1, .9, 1.2]),
        (TransformTool.scale, [1.1, 1.1, 1.1]),
      ]) {
        final before = List.of(c.objects);
        expect(c.transformSelection(ids, tool, delta, c.revision), isTrue);
        final after = List.of(c.objects);
        c.undo();
        expect(c.objects, before);
        expect(c.selectedIds, ids);
        c.redo();
        expect(c.objects, after);
        expect(c.selectedIds, ids);
      }
      final transformed = List.of(c.objects), path = await c.saveProject();
      expect(c.error, isNull);
      expect(path, isNotNull);
      c.newProject();
      await c.importFiles([XFile(path!)]);
      expect(c.error, isNull);
      expect(c.objects.length, 2);
      for (var j = 0; j < transformed.length; j++) {
        final imported = c.objects[j], original = transformed[j];
        expect(imported.position, original.position);
        expect(imported.rotation, original.rotation);
        expect(imported.scale, original.scale);
        expect(imported.overrides, original.overrides);
        expect(imported.layerRanges, original.layerRanges);
        final before = original.transformed(), after = imported.transformed();
        expect(after.length, before.length);
        for (var i = 0; i < before.length; i++) {
          expect(after[i], closeTo(before[i], .001));
        }
        c.select(imported.id);
        c.ground();
      }
      expect(c.placementErrors, isEmpty);
      // Tilted surfaces may have no printable first-layer extrusion in Orca.
      c.setSetting('enable_support', '1');
      c.setSetting('support_type', 'normal(auto)');
      c.setSetting('support_style', 'default');
      await c.slice();
      expect(c.error, isNull);
      expect(c.output, isNotNull);
      expect(await File(c.output!).length(), greaterThan(1000));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
