import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// A platform-independent triangle mesh in millimetres, centred on XY and grounded on Z.
class MeshData {
  final String name;
  final Float32List vertices;
  final List<double> dimensions;
  int get triangleCount => vertices.length ~/ 9;
  const MeshData(this.name, this.vertices, this.dimensions);

  static MeshData fromStl(Uint8List bytes, String name) {
    const maxTriangles = 600000;
    if (bytes.length > 100 * 1024 * 1024) {
      throw const FormatException(
        'Die STL-Datei darf höchstens 100 MB groß sein.',
      );
    }
    Float32List points;
    final data = ByteData.sublistView(bytes);
    final count = bytes.length >= 84 ? data.getUint32(80, Endian.little) : 0;
    final binary =
        bytes.length >= 84 && count > 0 && 84 + count * 50 == bytes.length;
    if (binary) {
      if (count > maxTriangles) {
        throw const FormatException(
          'Das Modell überschreitet 600.000 Dreiecke. Bitte vorher vereinfachen.',
        );
      }
      points = Float32List(count * 9);
      for (var t = 0; t < count; t++) {
        for (var k = 0; k < 9; k++) {
          points[t * 9 + k] = data.getFloat32(
            84 + t * 50 + 12 + k * 4,
            Endian.little,
          );
        }
      }
    } else {
      String text;
      try {
        text = utf8.decode(bytes);
      } on FormatException {
        throw const FormatException(
          'Die binäre STL-Datei ist beschädigt oder unvollständig.',
        );
      }
      if (!text.trimLeft().toLowerCase().startsWith('solid')) {
        throw const FormatException('Keine gültige STL-Datei.');
      }
      final values = <double>[];
      var facetVertices = 0;
      var inFacet = false;
      var facets = 0;
      for (final line in const LineSplitter().convert(text)) {
        final words = line.trim().split(RegExp(r'\s+'));
        if (words.isEmpty) continue;
        switch (words.first.toLowerCase()) {
          case 'facet':
            if (inFacet) {
              throw const FormatException('Ungültige STL-Flächenstruktur.');
            }
            inFacet = true;
            facetVertices = 0;
          case 'vertex':
            if (!inFacet || words.length != 4 || facetVertices >= 3) {
              throw const FormatException('Ungültiges STL-Dreieck.');
            }
            values.addAll(words.skip(1).map(double.parse));
            facetVertices++;
          case 'endfacet':
            if (!inFacet || facetVertices != 3) {
              throw const FormatException('Unvollständiges STL-Dreieck.');
            }
            inFacet = false;
            facets++;
            if (facets > maxTriangles) {
              throw const FormatException(
                'Das Modell überschreitet 600.000 Dreiecke.',
              );
            }
        }
      }
      if (inFacet || facets == 0 || values.length != facets * 9) {
        throw const FormatException(
          'Die STL-Datei enthält keine vollständigen Dreiecke.',
        );
      }
      points = Float32List.fromList(values);
    }
    return normalize(name, points);
  }

  static MeshData normalize(String name, Float32List points) {
    if (points.isEmpty || points.length % 9 != 0) {
      throw const FormatException('Leeres oder ungültiges Modell.');
    }
    final low = List<double>.filled(3, double.infinity);
    final high = List<double>.filled(3, double.negativeInfinity);
    for (var i = 0; i < points.length; i++) {
      final value = points[i];
      if (!value.isFinite || value.abs() > 1000000) {
        throw const FormatException('Ungültige Modellkoordinaten.');
      }
      final axis = i % 3;
      low[axis] = math.min(low[axis], value);
      high[axis] = math.max(high[axis], value);
    }
    final dimensions = List.generate(3, (i) => high[i] - low[i]);
    if (dimensions.any((v) => v < 0.0001)) {
      throw const FormatException('Das Modell hat kein druckbares Volumen.');
    }
    final origin = [(low[0] + high[0]) / 2, (low[1] + high[1]) / 2, low[2]];
    for (var i = 0; i < points.length; i++) {
      points[i] -= origin[i % 3];
    }
    return MeshData(name, points, dimensions);
  }

  List<double> sizeAt(double scale, double angle) {
    final a = angle * math.pi / 180;
    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (var i = 0; i < vertices.length; i += 3) {
      final x = vertices[i] * math.cos(a) - vertices[i + 1] * math.sin(a);
      final y = vertices[i] * math.sin(a) + vertices[i + 1] * math.cos(a);
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    return [
      (maxX - minX) * scale,
      (maxY - minY) * scale,
      dimensions[2] * scale,
    ];
  }

  Float32List transformed(double scale, double angle, double bedSize) {
    final output = Float32List(vertices.length);
    final a = angle * math.pi / 180, c = math.cos(a), s = math.sin(a);
    for (var i = 0; i < vertices.length; i += 3) {
      output[i] = (vertices[i] * c - vertices[i + 1] * s) * scale + bedSize / 2;
      output[i + 1] =
          (vertices[i] * s + vertices[i + 1] * c) * scale + bedSize / 2;
      output[i + 2] = vertices[i + 2] * scale;
    }
    return output;
  }

  Uint8List toBinaryStl(double scale, double angle, double bedSize) {
    final p = transformed(scale, angle, bedSize);
    final data = ByteData(84 + triangleCount * 50);
    data.setUint32(80, triangleCount, Endian.little);
    for (var t = 0; t < triangleCount; t++) {
      for (var k = 0; k < 9; k++) {
        data.setFloat32(84 + t * 50 + 12 + k * 4, p[t * 9 + k], Endian.little);
      }
    }
    return data.buffer.asUint8List();
  }

  static MeshData demo() {
    const p = [
      [0.0, 0.0, 0.0],
      [30.0, 0.0, 0.0],
      [30.0, 30.0, 0.0],
      [0.0, 30.0, 0.0],
      [0.0, 0.0, 30.0],
      [30.0, 0.0, 30.0],
      [30.0, 30.0, 30.0],
      [0.0, 30.0, 30.0],
    ];
    const faces = [
      [0, 2, 1],
      [0, 3, 2],
      [4, 5, 6],
      [4, 6, 7],
      [0, 1, 5],
      [0, 5, 4],
      [1, 2, 6],
      [1, 6, 5],
      [2, 3, 7],
      [2, 7, 6],
      [3, 0, 4],
      [3, 4, 7],
    ];
    return normalize(
      'Kalibrierwürfel.stl',
      Float32List.fromList([
        for (final f in faces)
          for (final v in f) ...p[v],
      ]),
    );
  }
}
