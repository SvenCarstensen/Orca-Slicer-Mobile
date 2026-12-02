import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:plate_studio/domain/mesh.dart';

void main() {
  test('binary STL round trip preserves dimensions and triangle count', () {
    final cube = MeshData.demo();
    final loaded = MeshData.fromStl(cube.toBinaryStl(2, 0, 256), 'cube.stl');
    expect(loaded.triangleCount, 12);
    expect(loaded.dimensions, [60, 60, 60]);
    expect(
      loaded.vertices.indexed
          .where((pair) => pair.$1 % 3 == 2)
          .map((pair) => pair.$2)
          .reduce((a, b) => a < b ? a : b),
      0,
    );
  });
  test('a solid-prefixed binary header is still recognised as binary', () {
    final data = MeshData.demo().toBinaryStl(1, 0, 256);
    data.setRange(0, 5, 'solid'.codeUnits);
    expect(MeshData.fromStl(data, 'binary.stl').triangleCount, 12);
  });
  test('truncated binary STL is rejected', () {
    final data = MeshData.demo().toBinaryStl(1, 0, 256);
    expect(
      () => MeshData.fromStl(data.sublist(0, data.length - 1), 'broken.stl'),
      throwsFormatException,
    );
  });
  test('non-finite coordinates and missing geometry are rejected', () {
    final data = MeshData.demo().toBinaryStl(1, 0, 256);
    ByteData.sublistView(data).setFloat32(96, double.nan, Endian.little);
    expect(() => MeshData.fromStl(data, 'nan.stl'), throwsFormatException);
    expect(
      () => MeshData.fromStl(Uint8List(84), 'empty.stl'),
      throwsFormatException,
    );
  });
  test('rotation and scaling keep geometry centred on the physical bed', () {
    final cube = MeshData.demo();
    final data = cube.transformed(2, 45, 256);
    var lowX = double.infinity, highX = double.negativeInfinity;
    for (var i = 0; i < data.length; i += 3) {
      if (data[i] < lowX) lowX = data[i];
      if (data[i] > highX) highX = data[i];
    }
    expect((lowX + highX) / 2, closeTo(128, 0.001));
    expect(highX - lowX, closeTo(84.8528, 0.001));
  });
}
