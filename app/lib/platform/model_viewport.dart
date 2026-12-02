import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../domain/mesh.dart';

/// Shared viewport contract; iOS registers Metal, Android can register its GPU backend.
class ModelViewport extends StatefulWidget {
  final MeshData? mesh;
  final List<Map<String, Object?>> objects;
  final String? selectedId;
  final ValueChanged<String>? onSelect;
  final double scale, rotation, bed;
  final double? depth;
  final String camera;
  final int revision, cameraReset;
  const ModelViewport({
    super.key,
    this.mesh,
    this.objects = const [],
    this.selectedId,
    this.onSelect,
    required this.scale,
    required this.rotation,
    required this.bed,
    this.depth,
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
    'vertices': widget.mesh?.vertices,
    'objects': widget.objects,
    'selected': widget.selectedId,
    'scale': widget.scale,
    'rotation': widget.rotation,
    'bed': widget.bed,
    'depth': widget.depth ?? widget.bed,
  };
  @override
  void didUpdateWidget(covariant ModelViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedId != oldWidget.selectedId) {
      _send('setSelection', widget.selectedId);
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

  Future<void> _send(String method, Object? args) async {
    try {
      await _channel?.invokeMethod<void>(method, args);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = 'Die 3D-Ansicht konnte nicht aktualisiert werden.',
        );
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
          if (call.method == 'selected' && call.arguments is String) {
            widget.onSelect?.call(call.arguments as String);
          }
        });
      },
    );
  }
}
