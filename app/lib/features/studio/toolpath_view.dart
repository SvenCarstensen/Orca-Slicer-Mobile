import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../domain/toolpath.dart';
import 'studio_controller.dart';

class ToolpathView extends StatefulWidget {
  final StudioController controller;
  const ToolpathView({super.key, required this.controller});
  @override
  State<ToolpathView> createState() => _ToolpathViewState();
}

class _ToolpathViewState extends State<ToolpathView> {
  static const initialYaw = .55, initialPitch = .65;
  bool travel = false, spatial = true;
  double yaw = initialYaw, pitch = initialPitch;
  String colorMode = 'Line type';
  final transform = TransformationController();
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  Widget _plateChoice(StudioController c) => SizedBox(
    width: 210,
    child: DropdownButton<int>(
      isExpanded: true,
      value: c.activePlate,
      items: [
        for (var i = 0; i < c.plates.length; i++)
          DropdownMenuItem(
            value: i,
            child: Text(
              '${c.plates[i]}${c.plateSlices.containsKey(i) ? ' ✓' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: c.busy
          ? null
          : (i) {
              if (i != null) c.selectPlate(i);
            },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, p = c.toolpath;
    if (p == null || p.layers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (c.plates.length > 1) _plateChoice(c),
            const Icon(Icons.layers_outlined, size: 56, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('Slice a plate or open G-code'),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: c.busy ? null : c.importGcode,
              icon: const Icon(Icons.folder_open),
              label: const Text('Open G-code'),
            ),
          ],
        ),
      );
    }
    final layer = c.previewLayer.clamp(0, p.layers.length - 1);
    final firstLayer = c.previewFirstLayer.clamp(0, layer);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (c.plates.length > 1) _plateChoice(c),
              Text(
                'Slicing result · ${Duration(seconds: p.seconds.round()).inHours} h ${(p.seconds / 60).round() % 60} min',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              DropdownButton<String>(
                value: colorMode,
                items: ['Line type', 'Filament', 'Speed']
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setState(() => colorMode = v!),
              ),
              ChoiceChip(
                label: const Text('3D'),
                selected: spatial,
                onSelected: (_) => setState(() => spatial = true),
              ),
              ChoiceChip(
                label: const Text('Top view'),
                selected: !spatial,
                onSelected: (_) => setState(() => spatial = false),
              ),
              FilterChip(
                label: const Text('Travel moves'),
                selected: travel,
                onSelected: (v) => setState(() => travel = v),
              ),
              IconButton(
                tooltip: 'Reset view',
                onPressed: () => setState(() {
                  spatial = true;
                  yaw = initialYaw;
                  pitch = initialPitch;
                  transform.value = Matrix4.identity();
                }),
                icon: const Icon(Icons.center_focus_strong),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (_, constraints) => InteractiveViewer(
                    transformationController: transform,
                    panEnabled: !spatial,
                    onInteractionUpdate: (details) {
                      if (spatial && details.pointerCount == 1) {
                        setState(() {
                          yaw += details.focalPointDelta.dx * .008;
                          pitch = (pitch + details.focalPointDelta.dy * .008)
                              .clamp(.05, 1.55);
                        });
                      }
                    },
                    minScale: .5,
                    maxScale: 12,
                    child: CustomPaint(
                      size: constraints.biggest,
                      painter: _Paths(
                        p,
                        firstLayer,
                        layer,
                        c.printer.bed,
                        c.printer.depth,
                        travel,
                        colorMode,
                        spatial,
                        yaw,
                        pitch,
                        c.printer.localBedShape,
                        c.printer.originX,
                        c.printer.originY,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 58,
                child: Column(
                  children: [
                    Text('${layer + 1}'),
                    Expanded(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: RangeSlider(
                          values: RangeValues(
                            firstLayer.toDouble(),
                            layer.toDouble(),
                          ),
                          min: 0,
                          max: (p.layers.length - 1).toDouble(),
                          divisions: p.layers.length > 1
                              ? p.layers.length - 1
                              : null,
                          semanticFormatterCallback: (v) =>
                              'Layer ${v.round() + 1}',
                          onChanged: p.layers.length > 1
                              ? (v) => c.setPreviewRange(
                                  v.start.round(),
                                  v.end.round(),
                                )
                              : null,
                        ),
                      ),
                    ),
                    Text('${firstLayer + 1}'),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 18,
            children: [
              Text(
                'Layers ${firstLayer + 1}–${layer + 1} / ${p.layers.length}',
              ),
              Text(
                'Z = ${p.layers[firstLayer].z.toStringAsFixed(2)}–${p.layers[layer].z.toStringAsFixed(2)} mm',
              ),
              Text('${p.segments} movement segments'),
              Text(
                spatial
                    ? '3D · Drag with a finger or Pencil to rotate · Pinch to zoom'
                    : 'Top view · Drag to pan · Pinch to zoom',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Paths extends CustomPainter {
  final Toolpath path;
  final int firstLayer, layer;
  final double width, depth, originX, originY;
  final List<List<double>> bedShape;
  final bool travel, spatial;
  final double yaw, pitch;
  final String mode;
  _Paths(
    this.path,
    this.firstLayer,
    this.layer,
    this.width,
    this.depth,
    this.travel,
    this.mode,
    this.spatial,
    this.yaw,
    this.pitch,
    this.bedShape,
    this.originX,
    this.originY,
  );
  static const colors = [
    Color(0xfff4a340),
    Color(0xffffd04d),
    Color(0xff56c8e8),
    Color(0xffbd83ea),
    Color(0xffee7188),
    Color(0xff3fd183),
    Color(0xffebeef0),
    Color(0xff6ba5ff),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min((size.width - 36) / width, (size.height - 36) / depth),
        offset = Offset(
          (size.width - width * s) / 2,
          (size.height - depth * s) / 2,
        );
    Offset project(double x, double y, [double z = 0]) {
      if (!spatial) {
        return Offset(offset.dx + x * s, offset.dy + (depth - y) * s);
      }
      final a = x - width / 2,
          b = y - depth / 2,
          rx = a * math.cos(yaw) - b * math.sin(yaw),
          ry = a * math.sin(yaw) + b * math.cos(yaw);
      return Offset(
        size.width / 2 + rx * s * .8,
        size.height * .6 -
            (ry * math.sin(pitch) + z * math.cos(pitch)) * s * .8,
      );
    }

    final bed = Path()
      ..addPolygon(bedShape.map((p) => project(p[0], p[1])).toList(), true);
    canvas.drawPath(bed, Paint()..color = const Color(0xff35363b));
    final grid = Paint()
      ..color = const Color(0xff48494f)
      ..strokeWidth = .5;
    canvas.save();
    canvas.clipPath(bed);
    for (double x = 0; x <= width; x += 10) {
      canvas.drawLine(project(x, 0), project(x, depth), grid);
    }
    for (double y = 0; y <= depth; y += 10) {
      canvas.drawLine(project(0, y), project(width, y), grid);
    }
    canvas.restore();
    // Both slider handles are inclusive, initially covering the entire model.
    for (var i = firstLayer; i <= layer; i++) {
      for (final v in path.layers[i].segments) {
        if (v[7] < 0 && !travel) continue;
        final color = v[7] < 0
            ? const Color(0xff60656d)
            : mode == 'Filament'
            ? colors[v[8].toInt() % colors.length]
            : mode == 'Speed'
            ? HSVColor.fromAHSV(
                1,
                240 - (v[9] / 300).clamp(0, 1) * 240,
                .8,
                .95,
              ).toColor()
            : colors[v[7].toInt() % colors.length];
        canvas.drawLine(
          project(v[0] - originX, v[1] - originY, v[2]),
          project(v[3] - originX, v[4] - originY, v[5]),
          Paint()
            ..color = color
            ..strokeWidth = math.max(.65, v[6] * s)
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Paths old) =>
      old.spatial != spatial ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.path != path ||
      old.firstLayer != firstLayer ||
      old.layer != layer ||
      old.travel != travel ||
      old.mode != mode ||
      old.width != width ||
      old.depth != depth ||
      old.originX != originX ||
      old.originY != originY ||
      old.bedShape.length != bedShape.length ||
      List.generate(
        bedShape.length,
        (i) => i,
      ).any((i) => !listEquals(old.bedShape[i], bedShape[i]));
}
