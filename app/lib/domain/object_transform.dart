import 'dart:math' as math;
import 'dart:typed_data';
import 'mesh.dart';
import 'scene.dart';

enum TransformTool {
  none('Auswahl'),
  move('Verschieben'),
  rotate('Drehen'),
  scale('Skalieren');

  final String label;
  const TransformTool(this.label);
}

/// Row-major Rz * Ry * Rx; shared scene semantics for iOS and future Android.
List<double> _rotation(List<double> degrees) {
  final a = degrees.map((v) => v * math.pi / 180).toList();
  final x = math.cos(a[0]), s = math.sin(a[0]);
  final y = math.cos(a[1]), t = math.sin(a[1]);
  final z = math.cos(a[2]), u = math.sin(a[2]);
  return [
    z * y,
    z * t * s - u * x,
    z * t * x + u * s,
    u * y,
    u * t * s + z * x,
    u * t * x - z * s,
    -t,
    y * s,
    y * x,
  ];
}

List<double> _vector(List<double> m, List<double> v) => [
  for (var i = 0; i < 3; i++)
    m[i * 3] * v[0] + m[i * 3 + 1] * v[1] + m[i * 3 + 2] * v[2],
];
List<double> _multiply(List<double> a, List<double> b) => [
  for (var i = 0; i < 3; i++)
    for (var j = 0; j < 3; j++)
      a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j],
];
List<double> _transpose(List<double> m) => [
  for (var j = 0; j < 3; j++)
    for (var i = 0; i < 3; i++) m[i * 3 + j],
];
List<double> _angles(List<double> m) {
  final y = math.asin((-m[6]).clamp(-1.0, 1.0));
  final regular = math.cos(y).abs() > 1e-8;
  return [
    (regular ? math.atan2(m[7], m[8]) : math.atan2(-m[5], m[4])) *
        180 /
        math.pi,
    y * 180 / math.pi,
    (regular ? math.atan2(m[3], m[0]) : 0.0) * 180 / math.pi,
  ];
}

extension ObjectTransform on SceneObject {
  /// Centre of the original local bounds, transformed into printer coordinates.
  /// This pivot stays fixed when rotating/scaling asymmetric or mirrored meshes.
  List<double> get transformPivot {
    final low = List.filled(3, double.infinity);
    final high = List.filled(3, double.negativeInfinity);
    for (var i = 0; i < mesh.vertices.length; i++) {
      final axis = i % 3, value = mesh.vertices[i];
      low[axis] = math.min(low[axis], value);
      high[axis] = math.max(high[axis], value);
    }
    final centre = _vector(_rotation(rotation), [
      for (var i = 0; i < 3; i++) (low[i] + high[i]) / 2 * scale[i],
    ]);
    return [for (var i = 0; i < 3; i++) position[i] + centre[i]];
  }

  /// Translation/rotation use world axes; scaling uses the object's local axes.
  /// Keep the mesh and metadata shared, and keep the pivot at its current height.
  SceneObject transformedBy(TransformTool tool, List<double> delta) {
    _validateDelta(tool, delta);
    if (tool == TransformTool.move) {
      return copyWith(
        position: [for (var i = 0; i < 3; i++) position[i] + delta[i]],
      );
    }
    final pivot = transformPivot, basis = _rotation(rotation);
    final offset = [for (var i = 0; i < 3; i++) position[i] - pivot[i]];
    late List<double> nextOffset;
    var angles = rotation, factors = scale;
    if (tool == TransformTool.rotate) {
      final change = _rotation(delta);
      angles = _angles(_multiply(change, basis));
      nextOffset = _vector(change, offset);
    } else {
      final local = _vector(_transpose(basis), offset);
      nextOffset = _vector(basis, [
        for (var i = 0; i < 3; i++) local[i] * delta[i],
      ]);
      factors = [for (var i = 0; i < 3; i++) scale[i] * delta[i]];
    }
    return copyWith(
      rotation: angles,
      scale: factors,
      position: [for (var i = 0; i < 3; i++) pivot[i] + nextOffset[i]],
    );
  }
}

void _validateDelta(TransformTool tool, List<double> delta) {
  if (tool == TransformTool.none ||
      delta.length != 3 ||
      delta.any((v) => !v.isFinite) ||
      (tool == TransformTool.scale && delta.any((v) => v < .01 || v > 100)) ||
      (tool == TransformTool.rotate && delta.any((v) => v.abs() > 3600)) ||
      (tool == TransformTool.move && delta.any((v) => v.abs() > 100000))) {
    throw const FormatException('Ungültige Transformation.');
  }
}

/// A selection uses its combined world bounds and printer axes. A single model
/// retains the local-axis behaviour above. No automatic grounding is applied.
List<SceneObject> transformObjects(
  List<SceneObject> objects,
  TransformTool tool,
  List<double> delta,
) {
  _validateDelta(tool, delta);
  if (objects.isEmpty) throw const FormatException('Leere Auswahl.');
  if (objects.length == 1 || tool == TransformTool.move) {
    return objects.map((o) => o.transformedBy(tool, delta)).toList();
  }
  final low = List.filled(3, double.infinity);
  final high = List.filled(3, double.negativeInfinity);
  for (final object in objects) {
    final b = object.bounds;
    for (var k = 0; k < 3; k++) {
      low[k] = math.min(low[k], b[k]);
      high[k] = math.max(high[k], b[k + 3]);
    }
  }
  final pivot = [for (var k = 0; k < 3; k++) (low[k] + high[k]) / 2];
  if (pivot.any((v) => !v.isFinite)) {
    throw const FormatException('Ungültige Modellgrenzen.');
  }
  final change = _rotation(delta);
  return objects.map((object) {
    final basis = _rotation(object.rotation);
    final offset = [for (var k = 0; k < 3; k++) object.position[k] - pivot[k]];
    if (tool == TransformTool.rotate) {
      final moved = _vector(change, offset);
      return object.copyWith(
        rotation: _angles(_multiply(change, basis)),
        position: [for (var k = 0; k < 3; k++) pivot[k] + moved[k]],
      );
    }
    final position = [
      for (var k = 0; k < 3; k++) pivot[k] + offset[k] * delta[k],
    ];
    final local = _multiply(_transpose(basis), [
      for (var i = 0; i < 9; i++) basis[i] * delta[i ~/ 3],
    ]);
    // Axis-aligned and proportional scaling stay editable as ordinary TRS.
    if ([1, 2, 3, 5, 6, 7].every((i) => local[i].abs() < 1e-10)) {
      return object.copyWith(
        position: position,
        scale: [for (var k = 0; k < 3; k++) object.scale[k] * local[k * 4]],
      );
    }
    // Nonuniform world scaling of a rotated part can introduce shear. Preserve
    // the exact preview by applying S^-1 R^T D R S to a new local mesh. Original
    // buffers remain immutable for undo; ids, settings and rotation are retained.
    if (object.scale.any((v) => !v.isFinite || v.abs() < .0001)) {
      throw const FormatException('Ungültige Modellskalierung.');
    }
    final matrix = [
      for (var i = 0; i < 9; i++)
        local[i] * object.scale[i % 3] / object.scale[i ~/ 3],
    ];
    final vertices = Float32List(object.mesh.vertices.length);
    final min = List.filled(3, double.infinity),
        max = List.filled(3, double.negativeInfinity);
    for (var i = 0; i < vertices.length; i += 3) {
      final source = object.mesh.vertices;
      for (var k = 0; k < 3; k++) {
        vertices[i + k] =
            matrix[k * 3] * source[i] +
            matrix[k * 3 + 1] * source[i + 1] +
            matrix[k * 3 + 2] * source[i + 2];
        if (!vertices[i + k].isFinite) {
          throw const FormatException('Modell zu groß.');
        }
        min[k] = math.min(min[k], vertices[i + k]);
        max[k] = math.max(max[k], vertices[i + k]);
      }
    }
    // Local STL assets are normalized when reopening a project. Normalize here
    // as well and compensate the object origin so the world geometry is exact.
    final origin = [(min[0] + max[0]) / 2, (min[1] + max[1]) / 2, min[2]];
    final shift = _vector(basis, [
      for (var k = 0; k < 3; k++) origin[k] * object.scale[k],
    ]);
    return object.copyWith(
      position: [for (var k = 0; k < 3; k++) position[k] + shift[k]],
      mesh: MeshData.normalize(object.mesh.name, vertices),
    );
  }).toList();
}

/// Keep attached volumes in the same parent-local position after numeric edits.
/// Baking changes coordinates only; triangle indices and paint stay stable.
SceneObject followParent(
  SceneObject child,
  SceneObject before,
  SceneObject after,
) {
  if (before.scale.any((v) => v.abs() < .0001)) {
    throw const FormatException('Ungültige Hauptobjekt-Skalierung.');
  }
  final inverse = _transpose(_rotation(before.rotation)),
      next = _rotation(after.rotation);
  final v = child.transformed();
  for (var i = 0; i < v.length; i += 3) {
    final local = _vector(inverse, [
      for (var k = 0; k < 3; k++) v[i + k] - before.position[k],
    ]);
    final point = _vector(next, [
      for (var k = 0; k < 3; k++) local[k] / before.scale[k] * after.scale[k],
    ]);
    for (var k = 0; k < 3; k++) {
      v[i + k] = point[k] + after.position[k];
    }
  }
  if (before.scale.reduce((a, b) => a * b) *
          after.scale.reduce((a, b) => a * b) <
      0) {
    for (var i = 0; i < v.length; i += 9) {
      for (var k = 0; k < 3; k++) {
        final x = v[i + 3 + k];
        v[i + 3 + k] = v[i + 6 + k];
        v[i + 6 + k] = x;
      }
    }
  }
  final low = List.filled(3, double.infinity),
      high = List.filled(3, double.negativeInfinity);
  for (var i = 0; i < v.length; i++) {
    final k = i % 3;
    low[k] = math.min(low[k], v[i]);
    high[k] = math.max(high[k], v[i]);
  }
  return child.copyWith(
    mesh: MeshData.normalize(child.name, v),
    position: [(low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]],
    rotation: const [0, 0, 0],
    scale: const [1, 1, 1],
  );
}
