import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/mesh.dart';
import '../../domain/print_settings.dart';
import '../../services/slicer_engine.dart';

class PlateController extends ChangeNotifier {
  MeshData? mesh;
  PrintSettings settings = const PrintSettings();
  double scale = 1, rotation = 0, progress = 0;
  bool busy = false;
  String? error, output;
  String status = 'Bereit für dein Modell';
  final SlicerEngine engine = SlicerEngine();
  int meshRevision = 0;
  bool _disposed = false;
  bool _cancelRequested = false;
  int _dimensionsRevision = -1;
  double _dimensionsScale = 0, _dimensionsRotation = 0;
  List<double> _dimensions = [0, 0, 0];
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    engine.cancel();
    super.dispose();
  }

  List<double> get dimensions {
    if (_dimensionsRevision != meshRevision ||
        _dimensionsScale != scale ||
        _dimensionsRotation != rotation) {
      _dimensions = mesh?.sizeAt(scale, rotation) ?? [0, 0, 0];
      _dimensionsRevision = meshRevision;
      _dimensionsScale = scale;
      _dimensionsRotation = rotation;
    }
    return _dimensions;
  }

  bool get fits {
    final d = dimensions, bed = settings.printer.bed;
    // Keep the centred model clear of the P1/X1 front-left excluded region.
    final margin =
        (settings.printer == PrinterProfile.p1s ||
            settings.printer == PrinterProfile.x1c)
        ? 28.0
        : 2.0;
    return d[0] <= bed - margin * 2 &&
        d[1] <= bed - margin * 2 &&
        d[2] <= settings.printer.height;
  }

  void _invalidate() {
    output = null;
    error = null;
    status = mesh == null ? 'Bereit für dein Modell' : 'Modell bereit';
    notifyListeners();
  }

  void updateSettings(PrintSettings value) {
    if (busy) return;
    settings = value;
    _invalidate();
  }

  void setScale(double value) {
    if (busy) return;
    scale = value;
    _invalidate();
  }

  void rotate() {
    if (busy) return;
    rotation = (rotation + 45) % 360;
    _invalidate();
  }

  void resetTransform() {
    if (busy) return;
    scale = 1;
    rotation = 0;
    _invalidate();
  }

  void demo() {
    if (busy) return;
    _setMesh(MeshData.demo());
  }

  void _setMesh(MeshData value) {
    mesh = value;
    meshRevision++;
    scale = 1;
    rotation = 0;
    _invalidate();
  }

  void remove() {
    if (busy) return;
    mesh = null;
    meshRevision++;
    _invalidate();
  }

  void dismissError() {
    error = null;
    notifyListeners();
  }

  Future<void> importModel() async {
    if (busy) return;
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'STL-Modell',
            extensions: ['stl'],
            uniformTypeIdentifiers: ['public.data'],
          ),
        ],
      );
      if (file == null) return;
      if (!file.name.toLowerCase().endsWith('.stl')) {
        throw const FormatException('Bitte eine STL-Datei auswählen.');
      }
      busy = true;
      status = 'Modell wird geladen …';
      notifyListeners();
      if (await file.length() > 100 * 1024 * 1024) {
        throw const FormatException(
          'Die STL-Datei darf höchstens 100 MB groß sein.',
        );
      }
      final bytes = await file.readAsBytes();
      final model = await compute(_parseStl, (bytes, file.name));
      _setMesh(model);
    } catch (e) {
      error = _message(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> slice() async {
    final model = mesh;
    if (busy || model == null) return;
    if (!fits) {
      error =
          'Das Modell passt mit diesen Abmessungen nicht auf die gewählte Druckplatte.';
      notifyListeners();
      return;
    }
    busy = true;
    _cancelRequested = false;
    error = null;
    output = null;
    progress = 0;
    status = 'Druckplatte wird gesliced …';
    notifyListeners();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final profileFile = File(
        '${dir.path}/profile-${settings.printer.id}.json',
      );
      await profileFile.writeAsString(
        await rootBundle.loadString(
          'assets/profiles/${settings.printer.id}.json',
        ),
        flush: true,
      );
      final vertices = await compute(_transform, (
        model,
        scale,
        rotation,
        settings.printer.bed,
      ));
      final path =
          '${dir.path}/plate-${DateTime.now().millisecondsSinceEpoch}.gcode';
      if (_cancelRequested || _disposed) throw SlicingCancelled();
      output = await engine.slice(
        vertices,
        profileFile.path,
        jsonEncode(settings.toJson()),
        path,
        (value) {
          progress = value;
          notifyListeners();
        },
      );
      status = 'Druckdatei ist bereit';
    } on SlicingCancelled {
      status = 'Slicing abgebrochen';
    } catch (e) {
      error = _message(e);
      status = 'Slicing fehlgeschlagen';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void cancel() {
    _cancelRequested = true;
    engine.cancel();
    status = 'Wird abgebrochen …';
    notifyListeners();
  }

  Future<String> exportModel() async {
    final model = mesh;
    if (model == null) throw StateError('Kein Modell geladen.');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/plate-model.stl');
    await file.writeAsBytes(
      model.toBinaryStl(scale, rotation, settings.printer.bed),
    );
    return file.path;
  }

  static String _message(Object e) => switch (e) {
    FormatException(:final message) => message,
    StateError(:final message) => message,
    _ => e.toString(),
  };
}

MeshData _parseStl((Uint8List, String) request) =>
    MeshData.fromStl(request.$1, request.$2);
Float32List _transform((MeshData, double, double, double) r) =>
    r.$1.transformed(r.$2, r.$3, r.$4);
