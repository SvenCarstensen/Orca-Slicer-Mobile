import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native orientation preserves editable projects and is atomic',
    (tester) async {
      final c = StudioController();
      addTearDown(c.dispose);
      await c.initialize();
      expect(c.error, isNull);
      c.demo();
      c.editObject(
        name: 'Deckel',
        position: [70, 80, 5],
        scale: [2, 1, .25],
        rotation: [25, 35, 17],
      );
      c.setSetting('wall_loops', '4', perObject: true);
      c.setLayerRanges([
        [0, 5, .12],
      ]);
      c.demo();
      c.editObject(
        name: 'Gespiegelt',
        position: [180, 160, 3],
        scale: [-1.5, .75, .3],
        rotation: [53, -21, 10],
      );
      c.demo();
      c.editObject(
        name: 'Offgeblendet',
        printable: false,
        rotation: [10, 20, 30],
      );
      c.addPlate();
      c.demo();
      c.editObject(name: 'Andere Plate', rotation: [20, 30, 40]);
      c.selectPlate(0);
      final before = List.of(c.objects);
      await c.autoOrient();
      expect(c.error, isNull);
      expect(c.busy, isFalse);
      expect(c.orienting, isFalse);
      for (var i = 0; i < 2; i++) {
        final old = before[i], next = c.objects[i];
        expect(next.mesh, same(old.mesh));
        expect(next.scale, old.scale);
        expect(next.id, old.id);
        expect(next.overrides, old.overrides);
        expect(next.layerRanges, old.layerRanges);
        expect(next.rotation.every((v) => v.isFinite), isTrue);
        expect(next.bounds[2], closeTo(0, .001));
        expect(next.bounds[5], closeTo(i == 0 ? 7.5 : 9, .02));
        for (var axis = 0; axis < 2; axis++) {
          expect(
            next.bounds[axis] + next.bounds[axis + 3],
            closeTo(old.bounds[axis] + old.bounds[axis + 3], .01),
          );
        }
      }
      expect(c.objects[2], same(before[2]));
      expect(c.objects[3], same(before[3]));
      final oriented = List.of(c.objects);
      c.undo();
      expect(c.objects, before);
      c.redo();
      expect(c.objects, oriented);

      c.configurePlate(locked: true);
      final lockedRevision = c.revision;
      await c.autoOrient();
      expect(c.revision, lockedRevision);
      c.configurePlate(locked: false);
      final cancelRevision = c.revision;
      void cancelAfterFirst() {
        if (c.orienting && c.progress > 0) {
          c.removeListener(cancelAfterFirst);
          c.cancel();
        }
      }

      c.addListener(cancelAfterFirst);
      await c.autoOrient();
      c.removeListener(cancelAfterFirst);
      expect(c.revision, cancelRevision);
      expect(c.objects, oriented);
      expect(c.status, 'Orientation cancelled');

      final project = await c.saveProject();
      expect(c.error, isNull);
      expect(project, isNotNull);
      c.newProject();
      await c.importFiles([XFile(project!)]);
      expect(c.error, isNull);
      for (var i = 0; i < oriented.length; i++) {
        expect(c.objects[i].rotation, oriented[i].rotation);
        expect(c.objects[i].scale, oriented[i].scale);
        expect(c.objects[i].position, oriented[i].position);
      }
      await c.slice();
      expect(c.error, isNull);
      expect(c.output, isNotNull);
      expect(await File(c.output!).length(), greaterThan(1000));

      // A bad later object must not apply earlier candidates or add an undo step.
      c.demo();
      c.editObject(name: 'Flach', scale: [1, 1, 0]);
      final invalid = List.of(c.objects), invalidRevision = c.revision;
      await c.autoOrient();
      expect(c.error, contains('solid 3D model'));
      expect(c.objects, invalid);
      expect(c.revision, invalidRevision);
      expect(c.busy, isFalse);
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
