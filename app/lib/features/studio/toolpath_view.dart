import 'dart:math' as math;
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
  bool travel = false, allLayers = false;
  String colorMode = 'Linientyp';
  final transform = TransformationController();
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, p = c.toolpath;
    if (p == null || p.layers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.layers_outlined, size: 56, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('Platte slicen oder G-Code öffnen'),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: c.busy ? null : c.importGcode,
              icon: const Icon(Icons.folder_open),
              label: const Text('G-Code öffnen'),
            ),
          ],
        ),
      );
    }
    final layer = c.previewLayer.clamp(0, p.layers.length - 1);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Slicing-Ergebnis · ${Duration(seconds: p.seconds.round()).inHours} h ${(p.seconds / 60).round() % 60} min',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              DropdownButton<String>(
                value: colorMode,
                items: ['Linientyp', 'Filament', 'Geschwindigkeit']
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setState(() => colorMode = v!),
              ),
              FilterChip(
                label: const Text('Fahrwege'),
                selected: travel,
                onSelected: (v) => setState(() => travel = v),
              ),
              FilterChip(
                label: const Text('Bis zur Schicht'),
                selected: allLayers,
                onSelected: (v) => setState(() => allLayers = v),
              ),
              IconButton(
                tooltip: 'Ansicht zurücksetzen',
                onPressed: () => transform.value = Matrix4.identity(),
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
                    minScale: .5,
                    maxScale: 12,
                    child: CustomPaint(
                      size: constraints.biggest,
                      painter: _Paths(
                        p,
                        layer,
                        c.printer.bed,
                        c.printer.depth,
                        travel,
                        allLayers,
                        colorMode,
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
                        child: Slider(
                          value: layer.toDouble(),
                          min: 0,
                          max: math.max(1, p.layers.length - 1).toDouble(),
                          divisions: math.max(1, p.layers.length - 1),
                          onChanged: (v) => c.setPreviewLayer(v.round()),
                        ),
                      ),
                    ),
                    const Text('1'),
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
              Text('Schicht ${layer + 1} / ${p.layers.length}'),
              Text('Z = ${p.layers[layer].z.toStringAsFixed(2)} mm'),
              Text('${p.segments} Bewegungssegmente'),
              const Text('Draufsicht · Pinch zum Zoomen'),
            ],
          ),
        ),
      ],
    );
  }
}

class _Paths extends CustomPainter {
  final Toolpath path;
  final int layer;
  final double width, depth;
  final bool travel, all;
  final String mode;
  _Paths(
    this.path,
    this.layer,
    this.width,
    this.depth,
    this.travel,
    this.all,
    this.mode,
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
    canvas.drawRect(
      offset & Size(width * s, depth * s),
      Paint()..color = const Color(0xff35363b),
    );
    Offset project(double x, double y) =>
        Offset(offset.dx + x * s, offset.dy + (depth - y) * s);
    final grid = Paint()
      ..color = const Color(0xff48494f)
      ..strokeWidth = .5;
    for (double x = 0; x <= width; x += 10) {
      canvas.drawLine(project(x, 0), project(x, depth), grid);
    }
    for (double y = 0; y <= depth; y += 10) {
      canvas.drawLine(project(0, y), project(width, y), grid);
    }
    for (var i = all ? 0 : layer; i <= layer; i++) {
      for (final v in path.layers[i].segments) {
        if (v[7] < 0 && !travel) continue;
        final color = v[7] < 0
            ? const Color(0xff60656d)
            : mode == 'Filament'
            ? colors[v[8].toInt() % colors.length]
            : mode == 'Geschwindigkeit'
            ? HSVColor.fromAHSV(
                1,
                240 - (v[9] / 300).clamp(0, 1) * 240,
                .8,
                .95,
              ).toColor()
            : colors[v[7].toInt() % colors.length];
        canvas.drawLine(
          project(v[0], v[1]),
          project(v[3], v[4]),
          Paint()
            ..color = i == layer ? color : color.withValues(alpha: .28)
            ..strokeWidth = math.max(.65, v[6] * s)
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Paths old) =>
      old.path != path ||
      old.layer != layer ||
      old.travel != travel ||
      old.all != all ||
      old.mode != mode ||
      old.width != width ||
      old.depth != depth;
}
