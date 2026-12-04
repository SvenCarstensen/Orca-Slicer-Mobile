import 'dart:math' as math;

/// A transient editing draft. Model geometry and project undo stay untouched
/// until the user applies the cut. Version also rejects delayed grip messages.
class CutPlaneDraft {
  final String id;
  final int revision, version, selectedConnector;
  final List<double> origin, normal, bounds;
  final String tool;
  final Map<String, Object?> options;
  CutPlaneDraft({
    required this.id,
    required this.revision,
    required this.version,
    required List<double> origin,
    required List<double> normal,
    required List<double> bounds,
    this.tool = 'move',
    this.selectedConnector = 0,
    Map<String, Object?> options = const {},
  }) : origin = List.unmodifiable(origin),
       normal = List.unmodifiable(normal),
       bounds = List.unmodifiable(bounds),
       options = Map.unmodifiable(options);

  String get connectorType => options['connectorType'] as String? ?? 'none';
  double value(String name, double fallback) =>
      (options[name] as num?)?.toDouble() ?? fallback;
  List<List<double>> get connectorPositions => connectorType == 'dovetail'
      ? [
          [value('dovetailX', 0), value('dovetailY', 0)],
        ]
      : ((options['connectorPositions'] as List?) ??
                const [
                  [0, 0],
                ])
            .map((p) => (p as List).map((v) => (v as num).toDouble()).toList())
            .toList();
  int get activeConnector =>
      selectedConnector.clamp(0, connectorPositions.length - 1);

  /// Shared with CutPlaneGizmo. Send the X axis to the slicer as well, so even
  /// an upside-down plane has exactly the same UV frame in preview and cut.
  List<double> get axisU {
    final n = normal;
    var u = n[2] > -.999999
        ? [1 - n[0] * n[0] / (1 + n[2]), -n[0] * n[1] / (1 + n[2]), -n[0]]
        : [1 - n[0] * n[0], -n[0] * n[1], -n[0] * n[2]];
    final length = math.sqrt(u.fold(0.0, (a, b) => a + b * b));
    return u.map((v) => v / length).toList();
  }

  List<double> get axisV {
    final u = axisU, n = normal;
    return [
      n[1] * u[2] - n[2] * u[1],
      n[2] * u[0] - n[0] * u[2],
      n[0] * u[1] - n[1] * u[0],
    ];
  }

  List<double> connectorWorld(List<double> uv) {
    final u = axisU, v = axisV;
    return List.generate(3, (i) => origin[i] + u[i] * uv[0] + v[i] * uv[1]);
  }

  String? get connectorIssue {
    if (connectorType == 'none') return null;
    if (options['keepLower'] == false || options['keepUpper'] == false) {
      return 'Verbinder benötigen beide Hälften.';
    }
    if (connectorType != 'dowel') return null;
    final positions = connectorPositions;
    final diameter =
        value('connectorDiameter', 4) + value('connectorClearance', .2);
    final depth = value('connectorDepth', 4), r = diameter / 2;
    for (var index = 0; index < positions.length; index++) {
      final center = connectorWorld(positions[index]);
      for (var i = 0; i < 3; i++) {
        final extent =
            normal[i].abs() * depth +
            r * math.sqrt(math.max(0, 1 - normal[i] * normal[i]));
        if (center[i] - extent < bounds[i] - .0001 ||
            center[i] + extent > bounds[i + 3] + .0001) {
          return 'Steckstift ${index + 1} liegt nicht vollständig im Modell.';
        }
      }
      for (var j = 0; j < index; j++) {
        final x = positions[index][0] - positions[j][0],
            y = positions[index][1] - positions[j][1];
        if (x * x + y * y <= diameter * diameter + .0001) {
          return 'Steckstifte dürfen sich nicht berühren oder überschneiden.';
        }
      }
    }
    return null;
  }

  double get radius => math.max(
    8,
    math.sqrt(
          List.generate(
            3,
            (i) => math.pow(bounds[i + 3] - bounds[i], 2),
          ).reduce((a, b) => a + b),
        ) *
        .65,
  );
  List<double> get angles => [
    math.asin((-normal[1]).clamp(-1, 1)) * 180 / math.pi,
    math.atan2(normal[0], normal[2]) * 180 / math.pi,
  ];
  bool get intersects {
    var low = 0.0, high = 0.0;
    for (var i = 0; i < 3; i++) {
      final a = (bounds[i] - origin[i]) * normal[i];
      final b = (bounds[i + 3] - origin[i]) * normal[i];
      low += math.min(a, b);
      high += math.max(a, b);
    }
    return low < -.00001 && high > .00001;
  }

  CutPlaneDraft copyWith({
    required int version,
    List<double>? origin,
    List<double>? normal,
    String? tool,
    int? selectedConnector,
    Map<String, Object?>? options,
  }) => CutPlaneDraft(
    id: id,
    revision: revision,
    version: version,
    bounds: bounds,
    origin: origin ?? this.origin,
    normal: normal ?? this.normal,
    tool: tool ?? this.tool,
    selectedConnector: selectedConnector ?? this.selectedConnector,
    options: options ?? this.options,
  );
}
