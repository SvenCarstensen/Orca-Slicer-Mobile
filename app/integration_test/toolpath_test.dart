import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:plate_studio/services/workspace_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'linear moves after arcs do not replay stale interpolation points',
    (tester) async {
      final dir = await getTemporaryDirectory(), api = const WorkspaceEngine();
      final file = File('${dir.path}/arc-regression.gcode');
      await file.writeAsString(
        '; Arc interpolation regression fixture\nG90\nM82\n; LAYER_CHANGE\n; Z:0.2\n; HEIGHT:0.2\n; WIDTH:0.4\n; FEATURE: Outer wall\nG1 Z0.2 F3000\nG1 X10 Y10 F3000\nG1 X20 Y10 E1 F600\nG3 X30 Y20 I0 J10 E2\nG1 X30 Y30 E3\n',
      );
      final output = '${dir.path}/arc-regression.json';
      await api.call({
        'operation': 'preview',
        'path': file.path,
        'output': output,
      });
      final j = jsonDecode(await File(output).readAsString()) as Map;
      final segments = (j['layers'] as List)
          .expand((l) => l['segments'] as List)
          .where((s) => (s[7] as num) >= 0)
          .toList();
      expect(segments.length, greaterThan(3));
      for (final s in segments) {
        expect(
          math.sqrt(
            math.pow((s[3] as num) - (s[0] as num), 2) +
                math.pow((s[4] as num) - (s[1] as num), 2),
          ),
          lessThanOrEqualTo(10.01),
        );
      }
      expect(segments.last[3], 30);
      expect(segments.last[4], 30);
    },
  );
}
