part 'generated_printers.dart';

class PrinterProfile {
  final String label, id, presetName;
  final double bed, height, depth, nozzle, defaultLayer;
  final int extruders;
  const PrinterProfile(
    this.label,
    this.id,
    this.bed,
    this.height, [
    double? depth,
    this.nozzle = .4,
    this.extruders = 1,
    this.presetName = '',
    this.defaultLayer = .2,
  ]) : depth = depth ?? bed;
  static const p1s = PrinterProfile(
    'Bambu Lab P1S',
    'p1s',
    256,
    256,
    256,
    .4,
    1,
    'Bambu Lab P1S 0.4 nozzle',
  );
  static const x1c = PrinterProfile(
    'Bambu Lab X1 Carbon',
    'x1c',
    256,
    256,
    256,
    .4,
    1,
    'Bambu Lab X1 Carbon 0.4 nozzle',
  );
  static const a1 = PrinterProfile(
    'Bambu Lab A1',
    'a1',
    256,
    256,
    256,
    .4,
    1,
    'Bambu Lab A1 0.4 nozzle',
  );
  static const a1mini = PrinterProfile(
    'Bambu Lab A1 mini',
    'a1mini',
    180,
    180,
    180,
    .4,
    1,
    'Bambu Lab A1 mini 0.4 nozzle',
  );
  static List<PrinterProfile> get values => _allPrinters;
  @override
  bool operator ==(Object other) => other is PrinterProfile && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class PrintSettings {
  final PrinterProfile printer;
  final double layerHeight;
  final int infill, walls;
  final bool supports;
  const PrintSettings({
    this.printer = PrinterProfile.p1s,
    this.layerHeight = 0.2,
    this.infill = 15,
    this.walls = 2,
    this.supports = false,
  });
  PrintSettings copyWith({
    PrinterProfile? printer,
    double? layerHeight,
    int? infill,
    int? walls,
    bool? supports,
  }) => PrintSettings(
    printer: printer ?? this.printer,
    layerHeight: layerHeight ?? this.layerHeight,
    infill: infill ?? this.infill,
    walls: walls ?? this.walls,
    supports: supports ?? this.supports,
  );
  Map<String, Object> toJson() => {
    'layer_height': layerHeight,
    'infill': infill,
    'walls': walls,
    'supports': supports,
  };
}
