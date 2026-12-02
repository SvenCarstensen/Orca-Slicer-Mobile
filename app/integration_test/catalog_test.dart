import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:plate_studio/domain/mesh.dart';
import 'package:plate_studio/domain/print_settings.dart';
import 'package:plate_studio/services/slicer_engine.dart';
import 'package:plate_studio/services/workspace_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final printer in PrinterProfile.values) {
    testWidgets('slices ${printer.presetName}', (tester) async {
      final dir = await getApplicationDocumentsDirectory();
      final profile = File('${dir.path}/${printer.id}.json');
      await profile.writeAsString(
        await rootBundle.loadString('assets/profiles/${printer.id}.json'),
      );
      final vertices = MeshData.demo().transformed(.2, 0, printer.bed);
      for (var i = 1; i < vertices.length; i += 3) {
        vertices[i] += (printer.depth - printer.bed) / 2;
      }
      final output = '${dir.path}/${printer.id}.gcode';
      await SlicerEngine().slice(
        vertices,
        profile.path,
        jsonEncode({'layer_height': printer.defaultLayer}),
        output,
        (_) {},
      );
      final text = await File(output).readAsString();
      expect(
        RegExp(r'^G1 .*E', multiLine: true).allMatches(text).length,
        greaterThan(30),
      );
      expect(text, contains(printer.label));
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
  testWidgets('native schema, project round-trip and toolpath preview', (
    tester,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final api = WorkspaceEngine();
    final schema = await api.call({
      'operation': 'schema',
      'profile': '${dir.path}/p1s.json',
    });
    expect((schema['fields'] as List).length, greaterThan(300));
    final stl = File('${dir.path}/cube.stl');
    await stl.writeAsBytes(MeshData.demo().toBinaryStl(1, 0, 256));
    final project = '${dir.path}/test.3mf';
    await api.call({
      'operation': 'project',
      'path': project,
      'profile': '${dir.path}/p1s.json',
      'objects': [
        {'path': stl.path, 'name': 'Round-trip cube'},
      ],
    });
    final loaded = await api.call({
      'operation': 'import',
      'path': project,
      'directory': '${dir.path}/imported',
    });
    expect(loaded['objects'], isNotEmpty);
    final preview = await api.call({
      'operation': 'preview',
      'path': '${dir.path}/p1s.gcode',
      'output': '${dir.path}/preview.json',
    });
    expect(preview['layers'], greaterThan(10));
  });
}
