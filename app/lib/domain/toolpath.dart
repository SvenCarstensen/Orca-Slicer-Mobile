class Toolpath {
  final List<ToolpathLayer> layers;
  final double seconds;
  final int segments;
  const Toolpath(this.layers, this.seconds, this.segments);
  factory Toolpath.fromJson(Map<String, dynamic> j) => Toolpath(
    (j['layers'] as List)
        .map(
          (l) => ToolpathLayer(
            (l['z'] as num).toDouble(),
            (l['segments'] as List)
                .map(
                  (s) => (s as List).map((v) => (v as num).toDouble()).toList(),
                )
                .toList(),
          ),
        )
        .where((l) => l.segments.any((s) => s[7] >= 0))
        .toList(),
    (j['seconds'] as num).toDouble(),
    j['segments'] as int,
  );
}

class ToolpathLayer {
  final double z;

  /// x/y/z start, x/y/z end, width, role (-1 = travel), filament, speed.
  final List<List<double>> segments;
  const ToolpathLayer(this.z, this.segments);
}
