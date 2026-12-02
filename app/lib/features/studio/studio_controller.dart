import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/mesh.dart';
import '../../domain/scene.dart';
import '../../domain/print_settings.dart';
import '../../domain/preset_catalog.dart';
import '../../domain/toolpath.dart';
import '../../services/slicer_engine.dart';
import '../../services/workspace_engine.dart';
import '../device/printer_controller.dart';
import '../device/cloud_controller.dart';

class StudioController extends ChangeNotifier {
  List<SceneObject> objects = [];
  List<String> plates = ['Platte 1'];
  int activePlate = 0, revision = 0, selectedTab = 0, previewLayer = 0;
  String? selectedId, error, output, projectPath;
  String projectName = 'Unbenannt',
      status = 'Bereit',
      processName = '',
      filamentName = '';
  PrinterProfile printer = PrinterProfile.p1s;
  Map<String, String> overrides = {};
  Map<String, dynamic> baseProfile = {};
  Set<String> filamentKeys = {};
  List<String> get filamentNames =>
      (baseProfile['filament_settings_id'] as List? ?? [filamentName])
          .cast<String>();
  List<Map<String, dynamic>> fields = [];
  Map<String, String> values = {};
  PresetCatalog? catalog;
  bool busy = false, slicing = false, _disposed = false, _cancel = false;
  double progress = 0;
  Toolpath? toolpath;
  MeshData? renderedMesh;
  final network = PrinterController();
  final cloud = CloudController();
  String? printPackage;
  final _slicer = SlicerEngine();
  final _native = WorkspaceEngine();
  final List<_Snapshot> _undo = [], _redo = [];
  SceneObject? get selection =>
      objects.where((o) => o.id == selectedId).firstOrNull;
  List<SceneObject> get plateObjects =>
      objects.where((o) => o.plate == activePlate).toList();
  bool get canUndo => _undo.isNotEmpty && !busy;
  bool get canRedo => _redo.isNotEmpty && !busy;
  List<Map<String, dynamic>> get processes =>
      catalog?.compatible(catalog!.processes, printer.presetName) ?? [];
  List<Map<String, dynamic>> get filaments =>
      catalog?.compatible(catalog!.filaments, printer.presetName) ?? [];
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _slicer.cancel();
    network.dispose();
    cloud.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    busy = true;
    try {
      await cloud.restore();
      catalog = await PresetCatalog.load();
      await _loadProfile();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
    }
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    baseProfile =
        (jsonDecode(
              await rootBundle.loadString('assets/profiles/${printer.id}.json'),
            )
            as Map<String, dynamic>);
    processName = baseProfile['print_settings_id'] as String;
    filamentName =
        (baseProfile['filament_settings_id'] as List).first as String;
    if (Platform.isIOS || Platform.isAndroid) {
      final path = await _profileFile();
      final data = await _native.call({'operation': 'schema', 'profile': path});
      filamentKeys = (data['filamentKeys'] as List? ?? [])
          .cast<String>()
          .toSet();
      fields = (data['fields'] as List).cast<Map<String, dynamic>>();
      values = Map<String, String>.from(data['values'] as Map);
    }
  }

  Future<String> _profileFile() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/studio-profile.json');
    await file.writeAsString(jsonEncode(baseProfile), flush: true);
    return file.path;
  }

  void clearError() {
    error = null;
    notifyListeners();
  }

  void setTab(int index) {
    selectedTab = index;
    notifyListeners();
  }

  void select(String id) {
    selectedId = id;
    notifyListeners();
  }

  void _checkpoint() {
    _undo.add(_Snapshot(this));
    if (_undo.length > 20) _undo.removeAt(0);
    _redo.clear();
  }

  void _changed() {
    revision++;
    output = null;
    printPackage = null;
    toolpath = null;
    error = null;
    status = 'Geändert';
    _render();
    notifyListeners();
  }

  void _render() {
    final items = plateObjects.where((o) => o.printable).toList();
    if (items.isEmpty) {
      renderedMesh = null;
      return;
    }
    final v = Float32List(items.fold(0, (n, o) => n + o.mesh.vertices.length));
    var cursor = 0;
    for (final o in items) {
      final p = o.transformed();
      for (var i = 0; i < p.length; i += 3) {
        p[i] -= printer.bed / 2;
        p[i + 1] -= printer.depth / 2;
      }
      v.setAll(cursor, p);
      cursor += p.length;
    }
    renderedMesh = MeshData(projectName, v, [
      printer.bed,
      printer.depth,
      printer.height,
    ]);
  }

  List<Map<String, Object?>> get viewportObjects {
    var start = 0;
    return [
      for (final o in plateObjects.where((o) => o.printable))
        (() {
          final item = <String, Object?>{
            'id': o.id,
            'start': start,
            'count': o.mesh.triangleCount * 3,
            'filament': o.filament,
          };
          start += o.mesh.triangleCount * 3;
          return item;
        })(),
    ];
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(_Snapshot(this));
    _undo.removeLast().restore(this);
    _changed();
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(_Snapshot(this));
    _redo.removeLast().restore(this);
    _changed();
  }

  Future<void> changePrinter(PrinterProfile value) async {
    if (busy) return;
    _checkpoint();
    busy = true;
    printer = value;
    overrides = {};
    _changed();
    try {
      await _loadProfile();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> choosePreset(Map<String, dynamic> preset, bool filament) async {
    if (busy) return;
    if (filament) {
      await setFilament(preset, 0);
      return;
    }
    _checkpoint();
    baseProfile = {
      ...baseProfile,
      ...Map<String, dynamic>.from(preset['config'] as Map),
    };
    processName = preset['name'] as String;
    baseProfile['print_settings_id'] = processName;
    overrides = {};
    if (filamentNames.length > 1) overrides['enable_prime_tower'] = '1';
    _changed();
    await _run('Profil laden …', _refreshSchema);
  }

  Future<void> setFilament(Map<String, dynamic> preset, int index) async {
    if (busy || index < 0 || index > 15) return;
    _checkpoint();
    final config = Map<String, dynamic>.from(preset['config'] as Map);
    final names = [...filamentNames];
    while (names.length <= index) {
      names.add(preset['name'] as String);
    }
    names[index] = preset['name'] as String;
    final next = Map<String, dynamic>.from(baseProfile);
    final keys = {
      ...filamentKeys,
      ...config.keys.where((k) => config[k] is List),
      'filament_ids',
      'filament_colour',
    };
    for (final key in keys) {
      final supplied = config[key], existing = baseProfile[key];
      if (supplied is! List && existing is! List) continue;
      final fallback = existing is List && existing.isNotEmpty
          ? existing.first
          : supplied is List && supplied.isNotEmpty
          ? supplied.first
          : '0';
      final vector = List<Object?>.generate(
        names.length,
        (i) => existing is List && i < existing.length ? existing[i] : fallback,
      );
      if (supplied is List && supplied.isNotEmpty) {
        vector[index] = supplied.first;
      }
      next[key] = vector;
    }
    final colors = List<String>.generate(
      names.length,
      (i) => ['#40BF6B', '#408CE6', '#F29D33', '#C74FAB'][i % 4],
    );
    next['filament_colour'] = colors;
    next['filament_settings_id'] = names;
    next['filament_map'] = List.filled(names.length, '1');
    // Same initial purge volumes as the upstream defaults; editable in settings.
    next['flush_volumes_vector'] = List.filled(names.length * 2, '140');
    next['flush_volumes_matrix'] = [
      for (var a = 0; a < names.length; a++)
        for (var b = 0; b < names.length; b++) a == b ? '0' : '280',
    ];
    baseProfile = next;
    filamentName = names.first;
    if (names.length > 1) overrides = {...overrides, 'enable_prime_tower': '1'};
    _changed();
    await _run('Filament laden …', _refreshSchema);
  }

  Future<void> removeLastFilament() async {
    if (busy || filamentNames.length <= 1) return;
    _checkpoint();
    final count = filamentNames.length - 1;
    final next = Map<String, dynamic>.from(baseProfile);
    for (final key in {
      ...filamentKeys,
      'filament_ids',
      'filament_colour',
      'filament_settings_id',
      'filament_map',
    }) {
      final value = next[key];
      if (value is List && value.length > count) {
        next[key] = value.take(count).toList();
      }
    }
    next['flush_volumes_vector'] = List.filled(count * 2, '140');
    next['flush_volumes_matrix'] = [
      for (var a = 0; a < count; a++)
        for (var b = 0; b < count; b++) a == b ? '0' : '280',
    ];
    baseProfile = next;
    objects = objects
        .map((o) => o.filament > count ? o.copyWith(filament: 1) : o)
        .toList();
    _changed();
    await _run('Filament entfernen …', _refreshSchema);
  }

  Future<void> _refreshSchema() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    try {
      final data = await _native.call({
        'operation': 'schema',
        'profile': await _profileFile(),
      });
      filamentKeys = (data['filamentKeys'] as List? ?? [])
          .cast<String>()
          .toSet();
      fields = (data['fields'] as List).cast();
      values = Map<String, String>.from(data['values'] as Map);
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  void setSetting(String key, String value, {bool perObject = false}) {
    if (busy) return;
    _checkpoint();
    if (perObject && selection != null) {
      _replace(
        selection!.copyWith(overrides: {...selection!.overrides, key: value}),
      );
    } else {
      overrides = {...overrides, key: value};
    }
    _changed();
  }

  void resetSetting(String key, {bool perObject = false}) {
    if (busy) return;
    _checkpoint();
    if (perObject && selection != null) {
      final v = {...selection!.overrides}..remove(key);
      _replace(selection!.copyWith(overrides: v));
    } else {
      overrides = {...overrides}..remove(key);
    }
    _changed();
  }

  String setting(String key, {bool perObject = false}) =>
      (perObject ? selection?.overrides[key] : null) ??
      overrides[key] ??
      values[key] ??
      baseProfile[key]?.toString() ??
      '';
  void _replace(SceneObject item) {
    objects = [
      for (final o in objects)
        if (o.id == item.id) item else o,
    ];
  }

  void editObject({
    String? name,
    List<double>? position,
    List<double>? rotation,
    List<double>? scale,
    bool? printable,
    int? plate,
    int? filament,
  }) {
    final o = selection;
    if (busy || o == null) return;
    _checkpoint();
    _replace(
      o.copyWith(
        name: name,
        position: position,
        rotation: rotation,
        scale: scale,
        printable: printable,
        plate: plate,
        filament: filament,
      ),
    );
    _changed();
  }

  void setLayerRanges(List<List<double>> ranges) {
    if (busy || selection == null) return;
    var last = 0.0;
    for (final r in ranges) {
      if (r.length != 3 ||
          r.any((v) => !v.isFinite) ||
          r[0] < last ||
          r[1] <= r[0] ||
          r[2] < .01 ||
          r[2] > 1) {
        throw const FormatException(
          'Ungültige oder überlappende Höhenbereiche.',
        );
      }
      last = r[1];
    }
    _checkpoint();
    _replace(
      selection!.copyWith(
        layerRanges: ranges.map((r) => List<double>.unmodifiable(r)).toList(),
      ),
    );
    _changed();
  }

  void ground() {
    final o = selection;
    if (busy || o == null) return;
    _checkpoint();
    _replace(o.grounded());
    _changed();
  }

  void mirror(int axis) {
    final o = selection;
    if (o == null) return;
    final s = [...o.scale];
    s[axis] *= -1;
    editObject(scale: s);
  }

  void rotate(int axis, double degrees) {
    final o = selection;
    if (o == null) return;
    final r = [...o.rotation];
    r[axis] += degrees;
    editObject(rotation: r);
    ground();
  }

  void duplicate() {
    final o = selection;
    if (busy || o == null) return;
    _checkpoint();
    final copy = o.copyWith(
      id: _id(),
      name: '${o.name} Kopie',
      position: [o.position[0] + 10, o.position[1] + 10, o.position[2]],
    );
    objects = [...objects, copy];
    selectedId = copy.id;
    _changed();
  }

  void remove() {
    if (busy || selection == null) return;
    _checkpoint();
    objects = objects.where((o) => o.id != selectedId).toList();
    selectedId = plateObjects.firstOrNull?.id;
    _changed();
  }

  void demo() {
    if (busy) return;
    addMesh(MeshData.demo());
  }

  void addMesh(MeshData mesh) {
    if (objects.fold(0, (n, o) => n + o.mesh.triangleCount) +
            mesh.triangleCount >
        600000) {
      throw const FormatException(
        'Das Projekt überschreitet 600.000 Dreiecke.',
      );
    }
    _checkpoint();
    final o = SceneObject(
      id: _id(),
      name: mesh.name,
      mesh: mesh,
      plate: activePlate,
      position: [printer.bed / 2, printer.depth / 2, 0],
    );
    objects = [...objects, o];
    selectedId = o.id;
    _changed();
  }

  void addPlate() {
    if (busy) return;
    _checkpoint();
    plates = [...plates, 'Platte ${plates.length + 1}'];
    activePlate = plates.length - 1;
    selectedId = null;
    _changed();
  }

  void selectPlate(int i) {
    if (busy) return;
    activePlate = i;
    selectedId = plateObjects.firstOrNull?.id;
    _changed();
  }

  void removePlate() {
    if (busy || plates.length == 1) return;
    _checkpoint();
    objects = [
      for (final o in objects)
        if (o.plate != activePlate)
          o.copyWith(plate: o.plate > activePlate ? o.plate - 1 : o.plate),
    ];
    plates = [...plates]..removeAt(activePlate);
    activePlate = math.min(activePlate, plates.length - 1);
    selectedId = plateObjects.firstOrNull?.id;
    _changed();
  }

  List<double> get usableArea {
    final area = [0.0, 0.0, printer.bed, printer.depth];
    // Shared reachable region keeps a single-filament plate valid on either extruder.
    for (final raw in baseProfile['extruder_printable_area'] as List? ?? []) {
      final points = '$raw'
          .split(',')
          .map((p) => p.split('x').map(double.parse).toList())
          .toList();
      if (points.isEmpty) continue;
      area[0] = math.max(area[0], points.map((p) => p[0]).reduce(math.min));
      area[1] = math.max(area[1], points.map((p) => p[1]).reduce(math.min));
      area[2] = math.min(area[2], points.map((p) => p[0]).reduce(math.max));
      area[3] = math.min(area[3], points.map((p) => p[1]).reduce(math.max));
    }
    return area;
  }

  List<List<double>> get exclusionAreas {
    final result = <List<double>>[];
    for (final key in ['bed_exclude_area', 'wrapping_exclude_area']) {
      final points = (baseProfile[key] as List? ?? [])
          .map((p) => '$p'.split('x').map(double.parse).toList())
          .toList();
      if (points.isNotEmpty) {
        result.add([
          points.map((p) => p[0]).reduce(math.min),
          points.map((p) => p[1]).reduce(math.min),
          points.map((p) => p[0]).reduce(math.max),
          points.map((p) => p[1]).reduce(math.max),
        ]);
      }
    }
    return result;
  }

  static bool _overlap(List<double> a, List<double> b, double gap) =>
      a[0] < b[2] + gap &&
      a[2] > b[0] - gap &&
      a[1] < b[3] + gap &&
      a[3] > b[1] - gap;
  void arrange() {
    if (busy) return;
    _checkpoint();
    final area = usableArea,
        excluded = exclusionAreas,
        occupied = <List<double>>[];
    for (final old in plateObjects.where((o) => o.printable)) {
      final o = old.grounded(), b = o.bounds, w = b[3] - b[0], d = b[4] - b[1];
      List<double>? spot;
      for (
        double y = area[1] + 8;
        y + d <= area[3] - 8 && spot == null;
        y += 8
      ) {
        for (double x = area[0] + 8; x + w <= area[2] - 8; x += 8) {
          final rect = [x, y, x + w, y + d];
          if ([...excluded, ...occupied].any((e) => _overlap(rect, e, 8))) {
            continue;
          }
          spot = rect;
          break;
        }
      }
      if (spot == null) {
        _undo.removeLast().restore(this);
        _render();
        error =
            'Nicht alle Objekte passen in den nutzbaren Bauraum. Nutze eine zusätzliche Platte.';
        notifyListeners();
        return;
      }
      occupied.add(spot);
      _replace(
        o.copyWith(
          position: [
            o.position[0] + spot[0] - b[0],
            o.position[1] + spot[1] - b[1],
            o.position[2],
          ],
        ),
      );
    }
    // Centre the packed group if that translation also avoids excluded regions.
    if (occupied.isNotEmpty) {
      final dx =
          (area[0] +
              area[2] -
              occupied.map((b) => b[0]).reduce(math.min) -
              occupied.map((b) => b[2]).reduce(math.max)) /
          2;
      final dy =
          (area[1] +
              area[3] -
              occupied.map((b) => b[1]).reduce(math.min) -
              occupied.map((b) => b[3]).reduce(math.max)) /
          2;
      if (!occupied.any(
        (b) => excluded.any(
          (e) => _overlap([b[0] + dx, b[1] + dy, b[2] + dx, b[3] + dy], e, 8),
        ),
      )) {
        for (final o in plateObjects.where((o) => o.printable)) {
          _replace(
            o.copyWith(
              position: [o.position[0] + dx, o.position[1] + dy, o.position[2]],
            ),
          );
        }
      }
    }
    _changed();
  }

  List<String> get placementErrors {
    final result = <String>[];
    final items = plateObjects.where((o) => o.printable).toList();
    for (final o in items) {
      final b = o.bounds, area = usableArea;
      if (b[0] < area[0] - .01 ||
          b[1] < area[1] - .01 ||
          b[2] < -.01 ||
          b[3] > area[2] + .01 ||
          b[4] > area[3] + .01 ||
          b[5] > printer.height + .01) {
        result.add('${o.name}: außerhalb des Bauraums');
      }
      if (exclusionAreas.any((e) => _overlap([b[0], b[1], b[3], b[4]], e, 2))) {
        result.add('${o.name}: in einer gesperrten Druckbettzone');
      }
    }
    return result;
  }

  Future<void> geometryAction(
    String action, {
    String? otherId,
    double size = 20,
    double height = 20,
    double? z,
    String text = '',
  }) async {
    if (busy) return;
    final original = selection;
    final create = ['cube', 'sphere', 'cylinder', 'text'].contains(action);
    if (!create && original == null) return;
    await _run('Geometrie berechnen …', () async {
      final temp = await (await getTemporaryDirectory()).createTemp(
        'geometry-',
      );
      try {
        final request = <String, Object?>{
          'operation': 'geometry',
          'action': action,
          'directory': temp.path,
          'size': size,
          'height': height,
          'text': text,
        };
        if (!create) {
          final input = File('${temp.path}/input.stl');
          await input.writeAsBytes(binaryStl(original!.transformed()));
          request['path'] = input.path;
          if (z != null) request['z'] = z;
        }
        if (otherId != null) {
          final other = objects.firstWhere((o) => o.id == otherId);
          final input = File('${temp.path}/other.stl');
          await input.writeAsBytes(binaryStl(other.transformed()));
          request['other'] = input.path;
        }
        final result = await _native.call(request);
        final generated = <SceneObject>[];
        for (final raw in result['objects'] as List) {
          final mesh = await compute(_parseStl, (
            await File(raw['path'] as String).readAsBytes(),
            create
                ? (action == 'text' ? text : action)
                : '${original!.name} ${generated.length + 1}',
          ));
          final position = create
              ? [printer.bed / 2, printer.depth / 2, 0.0]
              : (raw['center'] as List)
                    .map((v) => (v as num).toDouble())
                    .toList();
          generated.add(
            SceneObject(
              id: _id(),
              name: mesh.name,
              mesh: mesh,
              plate: activePlate,
              position: position,
              filament: create ? 1 : original!.filament,
              overrides: create ? {} : original!.overrides,
            ),
          );
        }
        final retained = create
            ? objects
            : objects
                  .where((o) => o.id != original!.id && o.id != otherId)
                  .toList();
        if ([
              ...retained,
              ...generated,
            ].fold(0, (n, o) => n + o.mesh.triangleCount) >
            600000) {
          throw const FormatException(
            'Das Projekt überschreitet 600.000 Dreiecke.',
          );
        }
        _checkpoint();
        objects = [...retained, ...generated];
        selectedId = generated.first.id;
        _changed();
        status = 'Geometrie aktualisiert';
      } finally {
        await temp.delete(recursive: true);
      }
    });
  }

  Future<void> importModels() async {
    if (busy) return;
    final files = await openFiles(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: '3D-Modelle und Projekte',
          extensions: ['stl', '3mf', 'step', 'stp', 'obj', 'amf', 'svg'],
          uniformTypeIdentifiers: ['public.data'],
        ),
      ],
    );
    if (files.isEmpty) return;
    await importFiles(files);
  }

  Future<void> importFiles(List<XFile> files) async {
    if (busy) return;
    await _run('Modelle importieren', () async {
      final temp = await getTemporaryDirectory();
      for (final file in files) {
        if (await file.length() > 100 * 1024 * 1024) {
          throw const FormatException(
            'Dateien dürfen höchstens 100 MB groß sein.',
          );
        }
        if (file.name.toLowerCase().endsWith('.stl')) {
          final mesh = await compute(_parseStl, (
            await file.readAsBytes(),
            file.name,
          ));
          addMesh(mesh);
        } else {
          final source = File('${temp.path}/${_id()}-${file.name}');
          await source.writeAsBytes(await file.readAsBytes());
          final result = await _native.call({
            'operation': 'import',
            'path': source.path,
            'directory': '${temp.path}/${_id()}',
          });
          final loaded = <SceneObject>[];
          final tablet = result['tablet'] as Map<String, dynamic>?;
          final names = tablet == null
              ? plates
              : List<String>.from(tablet['plates'] as List);
          if (names.isEmpty || names.length > 100) {
            throw const FormatException('Ungültige Druckplatten.');
          }
          for (final raw in result['objects'] as List) {
            final f = File(raw['path'] as String);
            final mesh = await compute(_parseStl, (
              await f.readAsBytes(),
              raw['name'] as String,
            ));
            List<double> vector(String key, List<double> fallback) {
              final v = raw[key] == null
                  ? fallback
                  : (raw[key] as List)
                        .map((v) => (v as num).toDouble())
                        .toList();
              if (v.length != 3 || v.any((v) => !v.isFinite)) {
                throw const FormatException('Ungültige Objektkoordinaten.');
              }
              return v;
            }

            final index = tablet == null ? activePlate : raw['plate'] as int;
            if (index < 0 || index >= names.length) {
              throw const FormatException('Ungültige Objektplatte.');
            }
            final position = tablet != null
                ? vector('position', [0, 0, 0])
                : file.name.toLowerCase().endsWith('.3mf')
                ? vector('center', [printer.bed / 2, printer.depth / 2, 0])
                : [printer.bed / 2, printer.depth / 2, 0.0];
            loaded.add(
              SceneObject(
                id: _id(),
                name: mesh.name,
                mesh: mesh,
                plate: index,
                position: position,
                rotation: vector('rotation', [0, 0, 0]),
                scale: vector('scale', [1, 1, 1]),
                printable: raw['printable'] as bool? ?? true,
                filament: raw['filament'] as int? ?? 1,
                layerRanges: (raw['layerRanges'] as List? ?? [])
                    .map(
                      (r) => (r as List)
                          .map((v) => (v as num).toDouble())
                          .toList(),
                    )
                    .toList(),
                overrides: Map<String, String>.from(
                  raw['settings'] as Map? ?? {},
                ),
              ),
            );
          }
          if (loaded.fold(0, (n, o) => n + o.mesh.triangleCount) > 600000) {
            throw const FormatException(
              'Das Projekt überschreitet 600.000 Dreiecke.',
            );
          }
          _checkpoint();
          if (tablet != null) {
            final profile = PrinterProfile.values
                .where((p) => p.id == tablet['printer'])
                .firstOrNull;
            if (profile == null) {
              throw const FormatException(
                'Unbekanntes Druckerprofil im Projekt.',
              );
            }
            printer = profile;
            plates = names;
            activePlate = (tablet['activePlate'] as int).clamp(
              0,
              plates.length - 1,
            );
            objects = loaded;
            projectName = tablet['name'] as String;
            baseProfile = Map<String, dynamic>.from(tablet['profile'] as Map);
            overrides = Map<String, String>.from(tablet['settings'] as Map);
            processName = baseProfile['print_settings_id'] as String;
            filamentName =
                (baseProfile['filament_settings_id'] as List).first as String;
            await _refreshSchema();
          } else {
            objects = [...objects, ...loaded];
          }
          selectedId = plateObjects.firstOrNull?.id;
          _changed();
          status = tablet != null ? 'Projekt geöffnet' : 'Geometrie importiert';
          if (tablet == null && file.name.toLowerCase().endsWith('.3mf')) {
            error = result['notice'] as String?;
          }
          await Directory(
            result['objects'].isEmpty
                ? '${temp.path}/none'
                : File(result['objects'][0]['path'] as String).parent.path,
          ).delete(recursive: true).catchError((_) => Directory(temp.path));
        }
      }
    });
  }

  Future<void> slice() async {
    if (busy || plateObjects.where((o) => o.printable).isEmpty) return;
    final problems = placementErrors;
    if (problems.isNotEmpty) {
      error = problems.join('\n');
      notifyListeners();
      return;
    }
    slicing = true;
    _cancel = false;
    progress = 0;
    await _run('Platte wird gesliced …', () async {
      output = null;
      toolpath = null;
      final profile = await _profileFile();
      final dir = await getApplicationDocumentsDirectory();
      final items = plateObjects.where((o) => o.printable).toList();
      final vertices = await compute(_merge, items);
      var offset = 0;
      final parts = <Map<String, Object?>>[];
      for (final item in items) {
        parts.add(item.metadata(offset));
        offset += item.mesh.triangleCount;
      }
      if (_cancel) throw SlicingCancelled();
      final path =
          '${dir.path}/plate-${activePlate + 1}-${DateTime.now().millisecondsSinceEpoch}.gcode';
      final data = {
        'objects': parts,
        'package_path': '$path.3mf',
        'layer_height':
            double.tryParse(setting('layer_height')) ?? printer.defaultLayer,
        'walls': int.tryParse(setting('wall_loops')) ?? 2,
        'infill':
            int.tryParse(
              setting('sparse_infill_density').replaceAll('%', ''),
            ) ??
            15,
        'supports': setting('enable_support') == '1',
        'overrides': overrides,
      };
      output = await _slicer.slice(vertices, profile, jsonEncode(data), path, (
        p,
      ) {
        progress = p;
        notifyListeners();
      });
      printPackage = '$path.3mf';
      slicing = false;
      status = 'Schichtvorschau wird aufgebaut …';
      notifyListeners();
      await _loadPreview(path);
      selectedTab = 1;
      status = 'Druckdatei ist bereit';
    });
    slicing = false;
    notifyListeners();
  }

  Future<void> _loadPreview(String path) async {
    final directory = await getTemporaryDirectory();
    final target = '${directory.path}/preview-${_id()}.json';
    await _native.call({
      'operation': 'preview',
      'path': path,
      'output': target,
    });
    toolpath = await compute(_parsePreview, await File(target).readAsString());
    previewLayer = math.max(0, toolpath!.layers.length - 1);
  }

  Future<void> importGcode() async {
    if (busy) return;
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'G-Code',
          extensions: ['gcode'],
          uniformTypeIdentifiers: ['public.data'],
        ),
      ],
    );
    if (file == null) return;
    await _run('G-Code öffnen …', () async {
      if (await file.length() > 100 * 1024 * 1024) {
        throw const FormatException('G-Code darf höchstens 100 MB groß sein.');
      }
      final dir = await getApplicationDocumentsDirectory();
      final local = File('${dir.path}/import-${_id()}.gcode');
      await local.writeAsBytes(await file.readAsBytes());
      await _loadPreview(local.path);
      output = local.path;
      selectedTab = 1;
      status = 'G-Code geöffnet';
    });
  }

  Future<String?> saveProject() async {
    if (busy || objects.isEmpty) return null;
    String? saved;
    await _run('Projekt speichern …', () async {
      final dir = await getApplicationDocumentsDirectory();
      final temp = await (await getTemporaryDirectory()).createTemp('project-');
      try {
        final path = '${dir.path}/project-${_id()}.3mf';
        final entries = <Map<String, Object?>>[];
        for (final o in objects) {
          final file = File('${temp.path}/world-${o.id}.stl');
          final local = File('${temp.path}/local-${o.id}.stl');
          await file.writeAsBytes(binaryStl(o.transformed()));
          await local.writeAsBytes(binaryStl(o.mesh.vertices));
          entries.add({
            'path': file.path,
            'localPath': local.path,
            'name': o.name,
            'filament': o.filament,
            'settings': o.overrides,
            'layerRanges': o.layerRanges,
          });
        }
        await _native.call({
          'operation': 'project',
          'path': path,
          'profile': await _profileFile(),
          'settings': overrides,
          'objects': entries,
          'tablet': {
            'version': 1,
            'name': projectName,
            'plates': plates,
            'activePlate': activePlate,
            'printer': printer.id,
            'profile': baseProfile,
            'settings': overrides,
            'objects': [
              for (final o in objects)
                {
                  'name': o.name,
                  'plate': o.plate,
                  'filament': o.filament,
                  'printable': o.printable,
                  'position': o.position,
                  'rotation': o.rotation,
                  'scale': o.scale,
                  'settings': o.overrides,
                  'layerRanges': o.layerRanges,
                },
            ],
          },
        });
        projectPath = saved = path;
        status = '3MF gespeichert';
      } finally {
        await temp.delete(recursive: true);
      }
    });
    return saved;
  }

  Future<String?> exportStl() async {
    final items = plateObjects.where((o) => o.printable).toList();
    if (items.isEmpty) return null;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/plate.stl');
    await file.writeAsBytes(binaryStl(await compute(_merge, items)));
    return file.path;
  }

  void cancel() {
    _cancel = true;
    _slicer.cancel();
    status = 'Wird abgebrochen …';
    notifyListeners();
  }

  void newProject() {
    if (busy) return;
    _checkpoint();
    objects = [];
    plates = ['Platte 1'];
    activePlate = 0;
    selectedId = null;
    projectName = 'Unbenannt';
    projectPath = null;
    _changed();
  }

  void setPreviewLayer(int i) {
    previewLayer = i;
    notifyListeners();
  }

  Future<void> _run(String message, Future<void> Function() action) async {
    busy = true;
    error = null;
    status = message;
    notifyListeners();
    try {
      await action();
    } on SlicingCancelled {
      status = 'Slicing abgebrochen';
    } catch (e) {
      error = e is FormatException ? e.message : e.toString();
      status = 'Vorgang fehlgeschlagen';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static String _id() => DateTime.now().microsecondsSinceEpoch.toString();
}

class _Snapshot {
  final List<SceneObject> objects;
  final List<String> plates;
  final int activePlate;
  final String? selection;
  final PrinterProfile printer;
  final Map<String, String> overrides;
  final Map<String, dynamic> profile;
  final String process, filament, name;
  final String? path;
  final Map<String, String> values;
  final List<Map<String, dynamic>> fields;
  _Snapshot(StudioController c)
    : objects = List.of(c.objects),
      plates = List.of(c.plates),
      activePlate = c.activePlate,
      selection = c.selectedId,
      printer = c.printer,
      overrides = Map.of(c.overrides),
      profile = Map.of(c.baseProfile),
      process = c.processName,
      filament = c.filamentName,
      name = c.projectName,
      path = c.projectPath,
      values = Map.of(c.values),
      fields = List.of(c.fields);
  void restore(StudioController c) {
    c.objects = List.of(objects);
    c.plates = List.of(plates);
    c.activePlate = activePlate;
    c.selectedId = selection;
    c.printer = printer;
    c.overrides = Map.of(overrides);
    c.baseProfile = Map.of(profile);
    c.processName = process;
    c.filamentName = filament;
    c.projectName = name;
    c.projectPath = path;
    c.values = Map.of(values);
    c.fields = List.of(fields);
  }
}

MeshData _parseStl((Uint8List, String) r) => MeshData.fromStl(r.$1, r.$2);
Float32List _merge(List<SceneObject> objects) {
  final out = Float32List(
    objects.fold(0, (n, o) => n + o.mesh.vertices.length),
  );
  var offset = 0;
  for (final o in objects) {
    final v = o.transformed();
    out.setAll(offset, v);
    offset += v.length;
  }
  return out;
}

Toolpath _parsePreview(String text) =>
    Toolpath.fromJson(jsonDecode(text) as Map<String, dynamic>);
