import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final artifacts = Directory('../Artifacts');
  await Directory('${artifacts.path}/screenshots').create(recursive: true);
  await Directory('${artifacts.path}/gcode').create(recursive: true);
  await integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      await File('${artifacts.path}/screenshots/$name.png').writeAsBytes(bytes);
      return true;
    },
    responseDataCallback: (data) async {
      await Directory(
        '${artifacts.path}/print-packages',
      ).create(recursive: true);
      final packages = data?['packages'] as Map<String, dynamic>? ?? {};
      for (final entry in packages.entries) {
        await File(
          '${artifacts.path}/print-packages/${entry.key}.gcode.3mf',
        ).writeAsBytes(base64Decode(entry.value as String));
      }
      final gcode = data?['gcode'] as Map<String, dynamic>? ?? {};
      final sizes = <String, int>{};
      for (final entry in gcode.entries) {
        final content = entry.value as String;
        await File(
          '${artifacts.path}/gcode/${entry.key}-demo.gcode',
        ).writeAsString(content);
        sizes[entry.key] = content.length;
      }
      await File('${artifacts.path}/integration-results.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert({'gcodeBytes': sizes}),
      );
    },
    writeResponseOnFailure: true,
  );
}
