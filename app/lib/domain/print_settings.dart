enum PrinterProfile {
  p1s('Bambu Lab P1S', 'p1s', 256, 256),
  x1c('Bambu Lab X1 Carbon', 'x1c', 256, 256),
  a1('Bambu Lab A1', 'a1', 256, 256),
  a1mini('Bambu Lab A1 mini', 'a1mini', 180, 180);

  final String label, id;
  final double bed, height;
  const PrinterProfile(this.label, this.id, this.bed, this.height);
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
