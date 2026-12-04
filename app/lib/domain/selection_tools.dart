import 'dart:math' as math;
import 'scene.dart';

List<double> selectionBounds(List<SceneObject> objects) {
  final bounds = objects.map((o) => o.bounds).toList();
  return [
    for (var k = 0; k < 6; k++)
      bounds.map((b) => b[k]).reduce(k < 3 ? math.min : math.max),
  ];
}

/// Align bounding-box faces or centres in printer coordinates.
List<SceneObject> alignObjects(List<SceneObject> items, int axis, int edge) {
  if (items.isEmpty || axis < 0 || axis > 2 || edge < -1 || edge > 1) {
    throw const FormatException('Ungültige Ausrichtung.');
  }
  final group = selectionBounds(items);
  double anchor(List<double> b) => edge < 0
      ? b[axis]
      : edge > 0
      ? b[axis + 3]
      : (b[axis] + b[axis + 3]) / 2;
  return [
    for (final o in items)
      o.copyWith(
        position: [
          for (var k = 0; k < 3; k++)
            o.position[k] + (k == axis ? anchor(group) - anchor(o.bounds) : 0),
        ],
      ),
  ];
}

/// Keep the outer objects fixed and equalise the gaps between their bounds.
List<SceneObject> distributeObjects(List<SceneObject> items, int axis) {
  if (items.length < 3 || axis < 0 || axis > 2) {
    throw const FormatException(
      'Zum Verteilen mindestens drei Objekte auswählen.',
    );
  }
  final boxes = {for (final o in items) o.id: o.bounds};
  final sorted = [...items]
    ..sort((a, b) => boxes[a.id]![axis].compareTo(boxes[b.id]![axis]));
  final lo = boxes[sorted.first.id]![axis],
      hi = boxes[sorted.last.id]![axis + 3];
  final widths = sorted
      .map((o) => boxes[o.id]![axis + 3] - boxes[o.id]![axis])
      .toList();
  final gap = (hi - lo - widths.reduce((a, b) => a + b)) / (sorted.length - 1);
  if (gap < -.001) {
    throw const FormatException(
      'Zu wenig Abstand für überschneidungsfreies Verteilen.',
    );
  }
  var cursor = lo;
  final result = <SceneObject>[];
  for (var i = 0; i < sorted.length; i++) {
    final o = sorted[i];
    result.add(
      o.copyWith(
        position: [
          for (var k = 0; k < 3; k++)
            o.position[k] + (k == axis ? cursor - boxes[o.id]![axis] : 0),
        ],
      ),
    );
    cursor += widths[i] + gap;
  }
  return result;
}
