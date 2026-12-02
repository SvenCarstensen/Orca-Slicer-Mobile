import 'dart:convert';
import 'package:flutter/services.dart';

class PresetCatalog {
  final List<Map<String, dynamic>> machines, processes, filaments;
  PresetCatalog(this.machines, this.processes, this.filaments);
  static Future<PresetCatalog> load() async {
    final j =
        jsonDecode(await rootBundle.loadString('assets/profiles/catalog.json'))
            as Map<String, dynamic>;
    return PresetCatalog(
      (j['machines'] as List).cast(),
      (j['process'] as List).cast(),
      (j['filament'] as List).cast(),
    );
  }

  List<Map<String, dynamic>> compatible(
    List<Map<String, dynamic>> presets,
    String printer,
  ) => presets.where((p) {
    final list = p['compatible'] as List;
    return list.isEmpty || list.contains(printer);
  }).toList();
}
