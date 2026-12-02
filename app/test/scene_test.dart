import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/domain/mesh.dart';
import 'package:plate_studio/domain/scene.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';

void main() {
  test('XYZ transform, grounding and mirror preserve physical geometry', () {
    final o = SceneObject(
      id: 'a',
      name: 'cube',
      mesh: MeshData.demo(),
      position: [100, 120, 7],
      rotation: [90, 0, 0],
      scale: [2, 1, 1],
    ).grounded();
    final b = o.bounds;
    expect(b[2], closeTo(0, .001));
    expect(b[3] - b[0], closeTo(60, .001));
    expect(b[5] - b[2], closeTo(30, .001));
    double volume(SceneObject object) {
      final v = object.transformed();
      double sum = 0;
      for (var i = 0; i < v.length; i += 9) {
        sum +=
            v[i] * (v[i + 4] * v[i + 8] - v[i + 5] * v[i + 7]) +
            v[i + 1] * (v[i + 5] * v[i + 6] - v[i + 3] * v[i + 8]) +
            v[i + 2] * (v[i + 3] * v[i + 7] - v[i + 4] * v[i + 6]);
      }
      return sum / 6;
    }

    expect(volume(o.copyWith(scale: [-2, 1, 1])), closeTo(volume(o), .01));
  });
  test('undo and redo restore plates, selection and object settings', () {
    final c = StudioController();
    addTearDown(c.dispose);
    c.demo();
    c.editObject(name: 'Part A', position: [50, 60, 0]);
    c.setSetting('wall_loops', '4', perObject: true);
    final id = c.selectedId;
    c.duplicate();
    expect(c.objects.length, 2);
    c.undo();
    expect(c.objects.length, 1);
    expect(c.selectedId, id);
    c.redo();
    expect(c.objects.length, 2);
    c.addPlate();
    c.demo();
    expect(c.objects.last.plate, 1);
    c.removePlate();
    expect(c.plates.length, 1);
    c.undo();
    expect(c.plates.length, 2);
    expect(c.objects.last.plate, 1);
    expect(c.objects.first.overrides['wall_loops'], '4');
  });
  test('arrangement fits objects and restores scene when too large', () {
    final c = StudioController();
    addTearDown(c.dispose);
    c.demo();
    c.duplicate();
    c.arrange();
    expect(c.placementErrors, isEmpty);
    final a = c.objects[0].bounds, b = c.objects[1].bounds;
    expect(a[3], lessThan(b[0]));
    c.editObject(scale: [20, 1, 1]);
    final positions = c.objects.map((o) => o.position).toList();
    c.arrange();
    expect(c.error, isNotNull);
    expect(c.objects.map((o) => o.position).toList(), positions);
  });
}
