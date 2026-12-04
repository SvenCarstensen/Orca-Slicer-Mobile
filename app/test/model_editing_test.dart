import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/domain/scene.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';

void main() {
  test(
    'painting is facet bounded, revision checked and one undo per stroke',
    () {
      final c = StudioController();
      addTearDown(c.dispose);
      c.demo();
      c.configurePaint(tool: 'support', value: 1);
      final id = c.selectedId!, revision = c.revision;
      expect(c.paintFaces(id, [0, 1], 'support', 1, revision), isTrue);
      expect(c.selection!.paint['support'], {0: 1, 1: 1});
      expect(c.paintFaces(id, [2], 'support', 1, revision), isFalse);
      expect(c.paintFaces(id, [999999], 'support', 1, c.revision), isFalse);
      expect(c.paintFaces(id, [2], 'seam', 1, c.revision), isFalse);
      c.undo();
      expect(c.selection!.paint, isEmpty);
      c.redo();
      expect(c.selection!.paint['support'], {0: 1, 1: 1});
      c.configurePaint(value: 0);
      expect(c.paintFaces(id, [1], 'support', 0, c.revision), isTrue);
      expect(c.selection!.paint['support'], {0: 1});
    },
  );
  test('paint metadata round trips and rejects invalid facets and states', () {
    final c = StudioController();
    addTearDown(c.dispose);
    c.demo();
    final o = c.selection!.copyWith(
      paint: {
        'material': {0: 2, 3: 1},
        'seam': {2: 2},
      },
    );
    expect(SceneObject.readPaint(o.paintJson, o.mesh.triangleCount), o.paint);
    for (final data in [
      {
        'other': [
          [0, 1],
        ],
      },
      {
        'seam': [
          [0, 3],
        ],
      },
      {
        'material': [
          [-1, 1],
        ],
      },
      {
        'support': [
          [0.5, 1],
        ],
      },
    ]) {
      expect(() => SceneObject.readPaint(data, 12), throwsFormatException);
    }
  });
  test(
    'attached volumes follow parent rotation, scale, plate and clipboard',
    () {
      final c = StudioController();
      addTearDown(c.dispose);
      c.demo();
      final parent = c.selection!;
      final child = SceneObject(
        id: 'child',
        name: 'Modifier',
        mesh: parent.mesh,
        parentId: parent.id,
        volumeType: 'modifier',
        position: [parent.position[0] + 10, parent.position[1], 0],
        scale: [.1, .1, .1],
        filament: 0,
        overrides: {'wall_loops': '5'},
      );
      c.objects = [parent, child];
      expect(c.selectedIds, {parent.id, child.id});
      c.editObject(
        position: [100, 100, 0],
        rotation: [0, 0, 90],
        scale: [2, 2, 2],
      );
      final next = c.objects.last;
      expect(next.position[0], closeTo(100, .001));
      expect(next.position[1], closeTo(120, .001));
      expect(next.overrides, child.overrides);
      c.undo();
      expect(c.objects, [parent, child]);
      c.copySelection();
      c.addPlate();
      c.pasteSelection();
      final root = c.plateObjects.firstWhere((o) => o.parentId == null);
      final copy = c.plateObjects.firstWhere((o) => o.parentId != null);
      expect(copy.parentId, root.id);
      expect(copy.volumeType, 'modifier');
      c.select(root.id);
      c.remove();
      expect(c.plateObjects, isEmpty);
      c.undo();
      expect(c.plateObjects.length, 2);
      c.select(copy.id);
      c.editObject(plate: 0);
      expect(c.selection!.plate, 1);
    },
  );
  test('nonprintable parent excludes its auxiliary volumes from slicing', () {
    final c = StudioController();
    addTearDown(c.dispose);
    c.demo();
    final parent = c.selection!;
    c.objects = [
      parent.copyWith(printable: false),
      SceneObject(
        id: 'child',
        name: 'Negative',
        mesh: parent.mesh,
        parentId: parent.id,
        volumeType: 'negative',
      ),
    ];
    expect(c.printableObjects(0), isEmpty);
  });
}
