import 'dart:math' as math;
import 'dart:typed_data';
import 'mesh.dart';

/// Immutable project objects; buffers are shared by undo snapshots, never mutated.
class SceneObject {
  final String id, name;
  final MeshData mesh;
  final int plate, filament;
  final bool printable;
  final List<double> position, rotation, scale;
  final Map<String, String> overrides;
  final List<List<double>> layerRanges;
  const SceneObject({
    required this.id,
    required this.name,
    required this.mesh,
    this.plate = 0,
    this.filament = 1,
    this.printable = true,
    this.position = const [0, 0, 0],
    this.rotation = const [0, 0, 0],
    this.scale = const [1, 1, 1],
    this.overrides = const {},
    this.layerRanges = const [],
  });
  SceneObject copyWith({
    String? id,
    String? name,
    int? plate,
    int? filament,
    bool? printable,
    List<double>? position,
    List<double>? rotation,
    List<double>? scale,
    Map<String, String>? overrides,
    List<List<double>>? layerRanges,
  }) => SceneObject(
    id: id ?? this.id,
    name: name ?? this.name,
    mesh: mesh,
    plate: plate ?? this.plate,
    filament: filament ?? this.filament,
    printable: printable ?? this.printable,
    position: position ?? this.position,
    rotation: rotation ?? this.rotation,
    scale: scale ?? this.scale,
    overrides: overrides ?? this.overrides,
    layerRanges: layerRanges ?? this.layerRanges,
  );
  Float32List transformed() {
    final result = Float32List(mesh.vertices.length);
    final a = rotation.map((v) => v * math.pi / 180).toList();
    final cx = math.cos(a[0]),
        sx = math.sin(a[0]),
        cy = math.cos(a[1]),
        sy = math.sin(a[1]),
        cz = math.cos(a[2]),
        sz = math.sin(a[2]);
    for (var i = 0; i < result.length; i += 3) {
      var x = mesh.vertices[i] * scale[0],
          y = mesh.vertices[i + 1] * scale[1],
          z = mesh.vertices[i + 2] * scale[2];
      final y1 = y * cx - z * sx, z1 = y * sx + z * cx;
      final x1 = x * cy + z1 * sy, z2 = -x * sy + z1 * cy;
      result[i] = x1 * cz - y1 * sz + position[0];
      result[i + 1] = x1 * sz + y1 * cz + position[1];
      result[i + 2] = z2 + position[2];
    }
    // Mirroring changes winding; reverse triangles to keep outward faces.
    if (scale[0] * scale[1] * scale[2] < 0) {
      for (var i = 0; i < result.length; i += 9) {
        for (var k = 0; k < 3; k++) {
          final v = result[i + 3 + k];
          result[i + 3 + k] = result[i + 6 + k];
          result[i + 6 + k] = v;
        }
      }
    }
    return result;
  }

  List<double> get bounds {
    final v = transformed();
    final b = [
      double.infinity,
      double.infinity,
      double.infinity,
      double.negativeInfinity,
      double.negativeInfinity,
      double.negativeInfinity,
    ];
    for (var i = 0; i < v.length; i++) {
      final k = i % 3;
      b[k] = math.min(b[k], v[i]);
      b[k + 3] = math.max(b[k + 3], v[i]);
    }
    return b;
  }

  SceneObject grounded() {
    final b = bounds;
    return copyWith(position: [position[0], position[1], position[2] - b[2]]);
  }

  Map<String, Object?> metadata(int first) => {
    'start': first,
    'count': mesh.triangleCount,
    'name': name,
    'filament': filament,
    'settings': overrides,
    'layerRanges': layerRanges,
  };
}

Uint8List binaryStl(Float32List vertices) {
  final data = ByteData(84 + vertices.length ~/ 9 * 50);
  data.setUint32(80, vertices.length ~/ 9, Endian.little);
  for (var t = 0; t < vertices.length ~/ 9; t++) {
    for (var k = 0; k < 9; k++) {
      data.setFloat32(
        84 + t * 50 + 12 + k * 4,
        vertices[t * 9 + k],
        Endian.little,
      );
    }
  }
  return data.buffer.asUint8List();
}
