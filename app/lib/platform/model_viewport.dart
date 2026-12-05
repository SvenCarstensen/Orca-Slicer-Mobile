import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/mesh.dart';
import '../domain/object_transform.dart';

typedef CutViewportPlane =
    bool Function(
      String id,
      int revision,
      int version,
      List<double> origin,
      List<double> normal,
    );

typedef MoveViewportObject =
    bool Function(String id, double dx, double dy, int revision);
typedef TransformViewportObject =
    bool Function(
      Set<String> ids,
      TransformTool tool,
      List<double> delta,
      int revision,
    );

/// Shared viewport contract; iOS registers Metal, Android can register its GPU backend.
class ModelViewport extends StatefulWidget {
  final MeshData? mesh;
  final List<Map<String, Object?>> objects;
  final String? selectedId;
  final Set<String> selectedIds;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onMoveStart;
  final ValueChanged<Offset>? onPlateContextMenu;
  final MoveViewportObject? onMove;
  final TransformViewportObject? onTransform;
  final TransformTool transformTool;
  final Map<String, Object?>? cutPlane;
  final CutViewportPlane? onCutPlane;
  final bool Function(Map<String, dynamic>)? onCutConnector;
  final String paintTool;
  final int paintValue;
  final double brushRadius;
  final bool Function(String, List<int>, String, int, int)? onPaint;
  final bool movementEnabled;
  final bool showLabels;
  final double scale, rotation, bed;
  final double? depth;
  final List<List<double>> bedShape;
  final String camera;
  final int revision, cameraReset;
  const ModelViewport({
    super.key,
    this.mesh,
    this.objects = const [],
    this.selectedId,
    this.selectedIds = const {},
    this.onSelect,
    this.onMoveStart,
    this.onPlateContextMenu,
    this.onMove,
    this.onTransform,
    this.transformTool = TransformTool.none,
    this.cutPlane,
    this.onCutPlane,
    this.onCutConnector,
    this.paintTool = 'none',
    this.paintValue = 1,
    this.brushRadius = 4,
    this.onPaint,
    this.movementEnabled = true,
    this.showLabels = false,
    required this.scale,
    required this.rotation,
    required this.bed,
    this.depth,
    this.bedShape = const [],
    this.camera = "iso",
    required this.revision,
    required this.cameraReset,
  });
  @override
  State<ModelViewport> createState() => _ModelViewportState();
}

class _ModelViewportState extends State<ModelViewport> {
  MethodChannel? _channel;
  String? _error;
  Map<String, Object?> get _parameters => {
    'cutPlane': widget.cutPlane,
    'vertices': widget.mesh?.vertices,
    'objects': widget.objects,
    'selected': widget.selectedId,
    'selectedIds': widget.selectedIds.toList(),
    'scale': widget.scale,
    'rotation': widget.rotation,
    'bed': widget.bed,
    'depth': widget.depth ?? widget.bed,
    'bedShape': widget.bedShape,
    'revision': widget.revision,
    'movementEnabled': widget.movementEnabled && widget.onMove != null,
    'showLabels': widget.showLabels,
    'paintTool': widget.paintTool,
    'paintValue': widget.paintValue,
    'brushRadius': widget.brushRadius,
    'gizmoTool': widget.onTransform == null
        ? 'none'
        : widget.transformTool.name,
  };
  @override
  void didUpdateWidget(covariant ModelViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cutPlane?['version'] != oldWidget.cutPlane?['version'] ||
        widget.cutPlane?['enabled'] != oldWidget.cutPlane?['enabled']) {
      _send('setCutPlane', widget.cutPlane);
    }
    if (widget.paintTool != oldWidget.paintTool ||
        widget.paintValue != oldWidget.paintValue ||
        widget.brushRadius != oldWidget.brushRadius) {
      _send('setPainting', {
        'paintTool': widget.paintTool,
        'paintValue': widget.paintValue,
        'brushRadius': widget.brushRadius,
      });
    }
    if (widget.transformTool != oldWidget.transformTool ||
        (widget.onTransform != null) != (oldWidget.onTransform != null)) {
      _send(
        'setGizmoTool',
        widget.onTransform == null ? 'none' : widget.transformTool.name,
      );
    }
    if (widget.showLabels != oldWidget.showLabels) {
      _send('setShowLabels', widget.showLabels);
    }
    if (widget.selectedId != oldWidget.selectedId ||
        !setEquals(widget.selectedIds, oldWidget.selectedIds)) {
      _send('setSelection', {
        'selected': widget.selectedId,
        'selectedIds': widget.selectedIds.toList(),
      });
    }
    if (widget.movementEnabled != oldWidget.movementEnabled ||
        (widget.onMove != null) != (oldWidget.onMove != null)) {
      _send(
        'setMovementEnabled',
        widget.movementEnabled && widget.onMove != null,
      );
    }
    if (widget.revision != oldWidget.revision) {
      _send('setMesh', _parameters);
    } else if (widget.scale != oldWidget.scale ||
        widget.rotation != oldWidget.rotation ||
        widget.bed != oldWidget.bed ||
        widget.depth != oldWidget.depth) {
      _send('setTransform', {
        'scale': widget.scale,
        'rotation': widget.rotation,
        'bed': widget.bed,
        'depth': widget.depth ?? widget.bed,
      });
    }
    if (widget.cameraReset != oldWidget.cameraReset) {
      _send('setCamera', widget.camera);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _send(String method, Object? args) async {
    try {
      await _channel?.invokeMethod<void>(method, args);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'The 3D view could not be updated.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: Colors.white)),
      );
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const Center(
        child: Icon(Icons.view_in_ar, color: Color(0xff68c6a1), size: 96),
      );
    }
    return UiKitView(
      viewType: 'plate_studio/viewport',
      creationParams: _parameters,
      creationParamsCodec: const StandardMessageCodec(),
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('plate_studio/viewport/$id');
        _channel!.setMethodCallHandler((call) async {
          if (!mounted) return false;
          if (call.method == 'cutConnectorChanged' && call.arguments is Map) {
            final args = Map<String, dynamic>.from(call.arguments as Map),
                plane = widget.cutPlane;
            if (plane == null ||
                plane['enabled'] != true ||
                plane['tool'] != 'connector' ||
                args['id'] != plane['id'] ||
                args['version'] != plane['version'] ||
                args['revision'] != widget.revision) {
              return false;
            }
            return widget.onCutConnector?.call(args) ?? false;
          }
          if (call.method == 'cutPlaneChanged' && call.arguments is Map) {
            final args = call.arguments as Map;
            final plane = widget.cutPlane;
            final origin = args['origin'], normal = args['normal'];
            if (plane == null ||
                plane['enabled'] != true ||
                args['id'] != plane['id'] ||
                args['revision'] != widget.revision ||
                args['version'] != plane['version'] ||
                origin is! List ||
                normal is! List ||
                origin.length != 3 ||
                normal.length != 3 ||
                [...origin, ...normal].any((v) => v is! num || !v.isFinite)) {
              return false;
            }
            return widget.onCutPlane?.call(
                  args['id'] as String,
                  args['revision'] as int,
                  args['version'] as int,
                  origin.map((v) => (v as num).toDouble()).toList(),
                  normal.map((v) => (v as num).toDouble()).toList(),
                ) ??
                false;
          }
          if (call.method == 'paintFaces' && call.arguments is Map) {
            final args = call.arguments as Map;
            if (args['id'] is! String ||
                args['faces'] is! List ||
                args['tool'] is! String ||
                args['value'] is! int ||
                args['revision'] is! int ||
                (args['faces'] as List).any((v) => v is! int)) {
              return false;
            }
            return widget.onPaint?.call(
                  args['id'] as String,
                  (args['faces'] as List).cast<int>(),
                  args['tool'] as String,
                  args['value'] as int,
                  args['revision'] as int,
                ) ??
                false;
          }
          if (call.method == 'selected' && call.arguments is String) {
            widget.onSelect?.call(call.arguments as String);
          } else if (call.method == 'moveStarted' && call.arguments is String) {
            widget.onMoveStart?.call(call.arguments as String);
          } else if (call.method == 'plateContextMenu' &&
              call.arguments is Map) {
            final args = call.arguments as Map;
            final x = args['x'], y = args['y'];
            final box = context.findRenderObject();
            if (mounted &&
                x is num &&
                y is num &&
                x.isFinite &&
                y.isFinite &&
                box is RenderBox) {
              widget.onPlateContextMenu?.call(
                box.localToGlobal(Offset(x.toDouble(), y.toDouble())),
              );
            }
          } else if (call.method == 'transformObject' &&
              call.arguments is Map) {
            final args = call.arguments as Map;
            final tool = TransformTool.values
                .where((t) => t.name == args['tool'])
                .firstOrNull;
            final delta = args['delta'];
            final ids = args['ids'];
            if (!widget.movementEnabled ||
                tool == null ||
                tool == TransformTool.none ||
                tool != widget.transformTool ||
                ids is! List ||
                ids.isEmpty ||
                ids.any((v) => v is! String) ||
                ids.toSet().length != ids.length ||
                !setEquals(ids.toSet(), widget.selectedIds) ||
                args['revision'] is! int ||
                delta is! List ||
                delta.length != 3 ||
                delta.any((v) => v is! num || !v.isFinite)) {
              return false;
            }
            return widget.onTransform?.call(
                  ids.cast<String>().toSet(),
                  tool,
                  delta.map((v) => (v as num).toDouble()).toList(),
                  args['revision'] as int,
                ) ??
                false;
          } else if (call.method == 'moveObject' && call.arguments is Map) {
            final args = call.arguments as Map;
            if (!widget.movementEnabled ||
                args['id'] is! String ||
                args['dx'] is! num ||
                args['dy'] is! num ||
                args['revision'] is! int) {
              return false;
            }
            return widget.onMove?.call(
                  args['id'] as String,
                  (args['dx'] as num).toDouble(),
                  (args['dy'] as num).toDouble(),
                  args['revision'] as int,
                ) ??
                false;
          }
        });
      },
    );
  }
}
