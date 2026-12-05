import 'dart:convert';
import 'package:flutter/services.dart';

class PresetCatalog {
  final List<Map<String, dynamic>> machines, processes, filaments;
  final List<Map<String, dynamic>> vendors;
  final Map<String, Map<String, dynamic>> _loaded = {};
  Set<String>? acceptedIds;
  PresetCatalog(
    this.machines,
    this.processes,
    this.filaments, [
    this.vendors = const [],
  ]);
  static Future<PresetCatalog> load() async {
    final j =
        jsonDecode(await rootBundle.loadString('assets/profiles/catalog.json'))
            as Map<String, dynamic>;
    return PresetCatalog(
      (j['machines'] as List).cast(),
      (j['process'] as List? ?? []).cast(),
      (j['filament'] as List? ?? []).cast(),
      (j['vendors'] as List? ?? []).cast(),
    );
  }

  /// Keep memory bounded by loading the selected manufacturer and shared library.
  Future<void> loadForPrinter(String vendor) async {
    if (vendors.isEmpty) return;
    acceptedIds = null;
    processes.clear();
    filaments.clear();
    for (final entry in vendors.where(
      (v) => v['vendor'] == vendor || v['vendor'] == 'OrcaFilamentLibrary',
    )) {
      final path = entry['path'] as String;
      final data = _loaded[path] ??=
          jsonDecode(await rootBundle.loadString('assets/profiles/$path'))
              as Map<String, dynamic>;
      processes.addAll((data['process'] as List).cast());
      filaments.addAll((data['filament'] as List).cast());
    }
    // At most the current vendor and the shared filament library remain cached.
    final paths = vendors
        .where(
          (v) => v['vendor'] == vendor || v['vendor'] == 'OrcaFilamentLibrary',
        )
        .map((v) => v['path'])
        .toSet();
    _loaded.removeWhere((key, _) => !paths.contains(key));
  }

  List<Map<String, dynamic>> get compatibilityMetadata => [
    for (final p in [...processes, ...filaments])
      {
        for (final key in [
          'id',
          'compatible',
          'condition',
          'printCondition',
          'excluded',
        ])
          if (p.containsKey(key)) key: p[key],
      },
  ];

  List<Map<String, dynamic>> compatible(
    List<Map<String, dynamic>> presets,
    String printer,
  ) => presets.where((p) {
    if (acceptedIds != null && p['id'] != null && p['vendor'] != null) {
      return acceptedIds!.contains(p['id']);
    }
    final list = p['compatible'] as List? ?? [];
    final excluded = p['excluded'] as List? ?? [];
    return !excluded.contains(printer) &&
        (list.isEmpty || list.contains(printer));
  }).toList();
}
