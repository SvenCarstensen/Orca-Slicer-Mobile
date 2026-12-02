import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:plate_studio/features/studio/studio_controller.dart';
import 'package:plate_studio/services/workspace_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'two project filaments produce actual tool changes and a print package',
    (tester) async {
      final c = StudioController();
      await c.initialize();
      expect(c.error, isNull);
      final preset = c.filaments.firstWhere((p) => p['name'] == c.filamentName);
      await c.setFilament(preset, 1);
      expect(c.error, isNull);
      expect(c.filamentNames.length, 2);
      c.demo();
      c.editObject(position: [100, 100, 0], scale: [.25, .25, .25]);
      c.duplicate();
      c.editObject(position: [130, 100, 0], filament: 2);
      c.setSetting(
        'extruder',
        '1',
        perObject: true,
      ); // A legacy imported setting cannot override the selected filament.
      await c.slice();
      expect(c.error, isNull);
      expect(c.printPackage, isNotNull);
      expect(
        c.toolpath!.layers
            .expand((l) => l.segments)
            .any((s) => s[7] >= 0 && s[8] == 1),
        true,
      );
      expect(await File(c.printPackage!).length(), greaterThan(1000));
      c.undo();
      c.undo();
      expect(c.objects.last.filament, 1);
      c.dispose();
    },
  );
  testWidgets(
    'variable layer ranges survive 3MF and change actual Z increments',
    (tester) async {
      final c = StudioController();
      await c.initialize();
      c.demo();
      c.editObject(scale: [.25, .25, .25]);
      c.setLayerRanges([
        [0, 3, .1],
        [3, 10, .2],
      ]);
      expect(c.error, isNull);
      final saved = await c.saveProject();
      expect(c.error, isNull);
      c.newProject();
      await c.importFiles([XFile(saved!)]);
      expect(c.selection!.layerRanges, [
        [0, 3, .1],
        [3, 10, .2],
      ]);
      await c.slice();
      expect(c.error, isNull);
      final zs = c.toolpath!.layers.map((l) => l.z).toList();
      final steps = [
        for (var i = 1; i < zs.length; i++) [zs[i], zs[i] - zs[i - 1]],
      ];
      expect(
        steps
            .where((s) => s[0] > 1 && s[0] < 2.5)
            .every((s) => (s[1] - .1).abs() < .002),
        true,
      );
      expect(
        steps
            .where((s) => s[0] > 4 && s[0] < 7)
            .every((s) => (s[1] - .2).abs() < .002),
        true,
      );
      expect(zs.where((z) => z > 1 && z < 2.5).length, greaterThan(10));
      c.dispose();
    },
  );
  testWidgets(
    'native cloud auth rejects an empty ticket before contacting the service',
    (tester) async {
      await expectLater(
        const WorkspaceEngine(
          entry: 'bs_cloud',
        ).call({'operation': 'ticket', 'ticket': '', 'region': 'GLOBAL'}),
        throwsStateError,
      );
    },
  );
}
