import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../domain/mesh.dart';
import '../../domain/cut_plane.dart';
import '../../domain/scene.dart';
import '../../domain/object_transform.dart';
import '../../domain/selection_tools.dart';
import '../../domain/print_settings.dart';
import '../../domain/preset_catalog.dart';
import '../../domain/toolpath.dart';
import '../../services/slicer_engine.dart';
import '../../services/workspace_engine.dart';
import '../../services/user_presets.dart';
import '../device/printer_controller.dart';
import '../device/cloud_controller.dart';

class StudioController extends ChangeNotifier {
  List<SceneObject> objects = [];
  List<String> plates = ['Plate 1'];
  Set<int> lockedPlates = {};
  Set<String> _selectedIds = {};
  String? _selectedId;
  String? get selectedId => _selectedId;
  set selectedId(String? value) {
    _selectedId = value;
    _selectedIds = value == null ? {} : {value};
  }

  Set<String> get selectedIds => Set.unmodifiable({
    ..._selectedIds,
    for (final o in objects)
      if (o.parentId != null && _selectedIds.contains(o.parentId)) o.id,
  });
  List<SceneObject> printableObjects(int plate) => objects
      .where(
        (o) =>
            o.plate == plate &&
            o.printable &&
            (o.parentId == null ||
                objects.any(
                  (p) => p.id == o.parentId && p.plate == plate && p.printable,
                )),
      )
      .toList();
  bool hasAttachments(String id) => objects.any((o) => o.parentId == id);
  CutPlaneDraft? _cutPlane;
  int _cutVersion = 0;
  CutPlaneDraft? get cutPlane => _cutPlane;
  @override
  void notifyListeners() {
    final plane = _cutPlane;
    if (plane != null &&
        (plane.revision != revision ||
            selection?.id != plane.id ||
            selectedTab != 0 ||
            selection?.plate != activePlate ||
            paintTool != 'none')) {
      _cutPlane = null;
    }
    if (!_disposed) super.notifyListeners();
  }

  bool beginCut() {
    final object = selection;
    if (busy ||
        object == null ||
        !object.printable ||
        object.parentId != null ||
        hasAttachments(object.id)) {
      error = 'Select a printable parent object without additional volumes.';
      notifyListeners();
      return false;
    }
    paintTool = 'none';
    selectedTab = 0;
    error = null;
    _cutPlane = CutPlaneDraft(
      id: object.id,
      revision: revision,
      version: ++_cutVersion,
      origin: object.transformPivot,
      normal: const [0, 0, 1],
      bounds: object.bounds,
    );
    notifyListeners();
    return true;
  }

  void cancelCut() {
    _cutPlane = null;
    notifyListeners();
  }

  void resetCutPlane() {
    final plane = _cutPlane;
    if (busy || plane == null) return;
    _cutPlane = plane.copyWith(
      version: ++_cutVersion,
      origin: selection!.transformPivot,
      normal: const [0, 0, 1],
    );
    notifyListeners();
  }

  void setCutTool(String tool) {
    if (busy ||
        _cutPlane == null ||
        !['move', 'rotate', 'connector'].contains(tool)) {
      return;
    }
    if (tool == 'connector' && _cutPlane!.connectorType == 'none') return;
    _cutPlane = _cutPlane!.copyWith(version: ++_cutVersion, tool: tool);
    notifyListeners();
  }

  void setCutConnectorType(String type) {
    final p = _cutPlane;
    if (busy || p == null || !['none', 'dowel', 'dovetail'].contains(type)) {
      return;
    }
    _cutPlane = p.copyWith(
      version: ++_cutVersion,
      selectedConnector: 0,
      tool: type == 'none' ? 'move' : 'connector',
      options: {
        'connectorDiameter': 4.0,
        'connectorDepth': 4.0,
        'connectorClearance': .2,
        'connectorPositions': [
          [0.0, 0.0],
        ],
        'dovetailWidth': 4.0,
        'dovetailDepth': 4.0,
        'dovetailAngle': 60.0,
        'dovetailDirection': 0.0,
        'dovetailX': 0.0,
        'dovetailY': 0.0,
        ...p.options,
        'connectorType': type,
        if (type != 'none') ...{'keepLower': true, 'keepUpper': true},
      },
    );
    error = null;
    notifyListeners();
  }

  void selectCutConnector(int index) {
    final p = _cutPlane;
    if (busy ||
        p == null ||
        index < 0 ||
        index >= p.connectorPositions.length) {
      return;
    }
    _cutPlane = p.copyWith(
      version: ++_cutVersion,
      selectedConnector: index,
      tool: 'connector',
    );
    notifyListeners();
  }

  void addCutConnector() {
    final p = _cutPlane;
    if (busy ||
        p == null ||
        p.connectorType != 'dowel' ||
        p.connectorPositions.length >= 16) {
      return;
    }
    final positions = p.connectorPositions, last = positions[p.activeConnector];
    positions.add([
      last[0] +
          p.value('connectorDiameter', 4) +
          p.value('connectorClearance', .2) +
          2,
      last[1],
    ]);
    _cutPlane = p.copyWith(
      version: ++_cutVersion,
      selectedConnector: positions.length - 1,
      tool: 'connector',
      options: {...p.options, 'connectorPositions': positions},
    );
    notifyListeners();
  }

  void removeCutConnector() {
    final p = _cutPlane;
    if (busy ||
        p == null ||
        p.connectorType != 'dowel' ||
        p.connectorPositions.length < 2) {
      return;
    }
    final positions = p.connectorPositions..removeAt(p.activeConnector);
    _cutPlane = p.copyWith(
      version: ++_cutVersion,
      selectedConnector: math.min(p.activeConnector, positions.length - 1),
      options: {...p.options, 'connectorPositions': positions},
    );
    notifyListeners();
  }

  bool updateCutConnector(Map<String, dynamic> args) {
    final p = _cutPlane,
        position = args['position'],
        angle = args['direction'],
        index = args['index'];
    if (busy ||
        p == null ||
        p.tool != 'connector' ||
        selectedTab != 0 ||
        selection?.id != p.id ||
        args['id'] != p.id ||
        args['revision'] != revision ||
        args['version'] != p.version ||
        args['kind'] != p.connectorType ||
        index is! int ||
        index < 0 ||
        index >= p.connectorPositions.length ||
        position is! List ||
        position.length != 2 ||
        position.any((v) => v is! num || !v.isFinite || v.abs() > 10000) ||
        angle is! num ||
        !angle.isFinite ||
        angle.abs() > 360) {
      return false;
    }
    final uv = position.map((v) => (v as num).toDouble()).toList();
    final positions = p.connectorPositions;
    positions[index] = uv;
    _cutPlane = p.copyWith(
      version: ++_cutVersion,
      selectedConnector: index,
      options: {
        ...p.options,
        if (p.connectorType == 'dowel') 'connectorPositions': positions,
        if (p.connectorType == 'dovetail') ...{
          'dovetailX': uv[0],
          'dovetailY': uv[1],
          'dovetailDirection': angle.toDouble(),
        },
      },
    );
    error = null;
    notifyListeners();
    return true;
  }

  bool updateCutPlane(
    String id,
    int sceneRevision,
    int version,
    List<double> origin,
    List<double> normal, {
    Map<String, Object?>? options,
    bool viewportCoordinates = false,
  }) {
    final plane = _cutPlane;
    if (busy ||
        plane == null ||
        plane.id != id ||
        selection?.id != id ||
        revision != sceneRevision ||
        plane.version != version ||
        selectedTab != 0 ||
        origin.length != 3 ||
        normal.length != 3 ||
        [...origin, ...normal].any((n) => !n.isFinite || n.abs() > 100000)) {
      return false;
    }
    final length = math.sqrt(normal.fold(0.0, (v, n) => v + n * n));
    if (length < .000001) return false;
    _cutPlane = plane.copyWith(
      version: ++_cutVersion,
      origin: [
        origin[0] + (viewportCoordinates ? printer.bed / 2 : 0),
        origin[1] + (viewportCoordinates ? printer.depth / 2 : 0),
        origin[2],
      ],
      normal: normal.map((n) => n / length).toList(),
      options: options,
      tool: options?['connectorType'] == 'none' && plane.tool == 'connector'
          ? 'move'
          : plane.tool,
    );
    error = null;
    notifyListeners();
    return true;
  }

  Map<String, Object?>? get cutViewport {
    final plane = _cutPlane;
    if (plane == null) return null;
    return {
      'id': plane.id,
      'revision': plane.revision,
      'version': plane.version,
      'origin': [
        plane.origin[0] - printer.bed / 2,
        plane.origin[1] - printer.depth / 2,
        plane.origin[2],
      ],
      'normal': plane.normal,
      'connectors': plane.options,
      'selectedConnector': plane.activeConnector,
      'radius': plane.radius,
      'tool': plane.tool,
      'enabled': !busy,
    };
  }

  Future<void> applyCut() async {
    final plane = _cutPlane;
    if (busy ||
        plane == null ||
        selection?.id != plane.id ||
        revision != plane.revision ||
        selectedTab != 0) {
      return;
    }
    if (!plane.intersects || plane.connectorIssue != null) {
      error = plane.connectorIssue ?? 'The cut plane is outside the model.';
      notifyListeners();
      return;
    }
    await geometryAction(
      'cut',
      options: {
        ...plane.options,
        'origin': plane.origin,
        'normal': plane.normal,
        'planeXAxis': plane.axisU,
      },
    );
  }

  String paintTool = 'none';
  int paintValue = 1;
  double brushRadius = 4;
  void configurePaint({String? tool, int? value, double? radius}) {
    if (busy) return;
    if (tool != null &&
        ['none', 'material', 'support', 'seam', 'fuzzy'].contains(tool)) {
      paintTool = tool;
    }
    paintValue = (value ?? paintValue).clamp(
      0,
      paintTool == 'material' ? filamentNames.length : 2,
    );
    if (radius != null) brushRadius = radius.clamp(.5, 30);
    notifyListeners();
  }

  bool paintFaces(
    String id,
    List<int> faces,
    String tool,
    int value,
    int sceneRevision,
  ) {
    if (busy ||
        revision != sceneRevision ||
        tool != paintTool ||
        value != paintValue ||
        !['material', 'support', 'seam', 'fuzzy'].contains(tool)) {
      return false;
    }
    final o = objects
        .where(
          (o) => o.id == id && o.plate == activePlate && o.volumeType == 'part',
        )
        .firstOrNull;
    if (o == null ||
        faces.isEmpty ||
        faces.any((f) => f < 0 || f >= o.mesh.triangleCount) ||
        value < 0 ||
        value > (tool == 'material' ? filamentNames.length : 2)) {
      return false;
    }
    final data = {...o.paint[tool] ?? <int, int>{}};
    for (final face in faces) {
      if (value == 0) {
        data.remove(face);
      } else {
        data[face] = value;
      }
    }
    if (mapEquals(data, o.paint[tool] ?? {})) return false;
    _checkpoint();
    if (tool == 'support' && value > 0) {
      overrides = {...overrides, 'enable_support': '1'};
    }
    _replace(
      o.copyWith(
        paint: Map.unmodifiable({
          ...o.paint,
          tool: Map<int, int>.unmodifiable(data),
        }),
      ),
    );
    _changed();
    return true;
  }

  void clearPaint() {
    if (busy || selection == null) return;
    _checkpoint();
    _replace(selection!.copyWith(paint: const {}));
    _changed();
  }

  bool get hasSelection => _selectedIds.isNotEmpty;
  bool get plateLocked => lockedPlates.contains(activePlate);
  int activePlate = 0, revision = 0, selectedTab = 0, previewLayer = 0;
  int previewFirstLayer = 0;
  String? error, output, projectPath;
  String projectName = 'Untitled',
      status = 'Ready',
      processName = '',
      filamentName = '';
  PrinterProfile printer = PrinterProfile.p1s;
  Map<String, String> overrides = {};
  Map<String, dynamic> baseProfile = {};
  Set<String> filamentKeys = {};
  Set<String> processKeys = {};
  List<Map<String, dynamic>> userPresets = [];
  UserPresets? _userLibrary;
  List<SceneObject> _clipboard = [];
  bool get canPaste => _clipboard.isNotEmpty && !busy;
  List<SceneObject> get selectedObjects =>
      plateObjects.where((o) => selectedIds.contains(o.id)).toList();
  final Map<int, PlateSlice> plateSlices = {};
  List<String> get filamentNames =>
      (baseProfile['filament_settings_id'] as List? ?? [filamentName])
          .cast<String>();
  List<Map<String, dynamic>> fields = [];
  Map<String, String> values = {};
  PresetCatalog? catalog;
  bool busy = false, slicing = false, _disposed = false, _cancel = false;
  bool orienting = false, showLabels = false;
  bool get canAutoOrient =>
      !busy &&
      !plateLocked &&
      plateObjects.any((o) => o.printable && o.parentId == null);
  double progress = 0;
  Toolpath? toolpath;
  MeshData? renderedMesh;
  final network = PrinterController();
  final cloud = CloudController();
  String? printPackage;
  final _slicer = SlicerEngine();
  final _native = WorkspaceEngine();
  final List<_Snapshot> _undo = [], _redo = [];
  SceneObject? get selection => _selectedIds.length == 1
      ? objects.where((o) => o.id == selectedId).firstOrNull
      : null;
  List<SceneObject> get plateObjects =>
      objects.where((o) => o.plate == activePlate).toList();
  bool get canUndo => _undo.isNotEmpty && !busy;
  bool get canRedo => _redo.isNotEmpty && !busy;
  List<Map<String, dynamic>> get processes =>
      catalog?.compatible([
        ...catalog!.processes,
        ...userPresets.where((p) => p['kind'] == 'process'),
      ], printer.presetName) ??
      [];
  List<Map<String, dynamic>> get filaments =>
      catalog?.compatible([
        ...catalog!.filaments,
        ...userPresets.where((p) => p['kind'] == 'filament'),
      ], printer.presetName) ??
      [];
  @override
  void dispose() {
    _disposed = true;
    _cancel = true;
    _slicer.cancel();
    network.dispose();
    cloud.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    busy = true;
    try {
      await cloud.restore();
      await cloud.restorePrintSettings();
      catalog = await PresetCatalog.load();
      await _loadProfile();
      if (Platform.isIOS || Platform.isAndroid) {
        _userLibrary = UserPresets(
          File(
            '${(await getApplicationDocumentsDirectory()).path}/user-presets.json',
          ),
        );
        userPresets = await _userLibrary!.read();
      }
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
    }
    notifyListeners();
  }

  Future<void> _loadProfile() async {
    await catalog?.loadForPrinter(printer.vendor);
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
      processKeys = (data['processKeys'] as List? ?? []).cast<String>().toSet();
      values = Map<String, String>.from(data['values'] as Map);
      if (catalog != null) {
        final compatible = await _native.call({
          'operation': 'compatible_presets',
          'profile': path,
          'printer': printer.presetName,
          'presets': catalog!.compatibilityMetadata,
        });
        catalog!.acceptedIds = (compatible['ids'] as List)
            .cast<String>()
            .toSet();
      }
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
    if (busy || !plateObjects.any((o) => o.id == id)) return;
    selectedId = id;
    notifyListeners();
  }

  void toggleSelection(String id) {
    if (busy || !plateObjects.any((o) => o.id == id)) return;
    _selectedIds = {..._selectedIds};
    if (!_selectedIds.remove(id)) _selectedIds.add(id);
    _selectedId = _selectedIds.firstOrNull;
    notifyListeners();
  }

  void clearSelection() {
    if (busy) return;
    selectedId = null;
    notifyListeners();
  }

  void selectForDrag(String id) {
    if (!_selectedIds.contains(id)) select(id);
  }

  void selectAllOnPlate() {
    if (busy) return;
    _selectedIds = plateObjects.map((o) => o.id).toSet();
    _selectedId = _selectedIds.firstOrNull;
    notifyListeners();
  }

  void toggleLabels() {
    showLabels = !showLabels;
    notifyListeners();
  }

  void _checkpoint() {
    _undo.add(_Snapshot(this));
    if (_undo.length > 20) _undo.removeAt(0);
    _redo.clear();
  }

  void _changed() {
    revision++;
    plateSlices.clear();
    output = null;
    printPackage = null;
    toolpath = null;
    error = null;
    status = 'Modified';
    _render();
    notifyListeners();
  }

  void _render() {
    final items = plateObjects;
    _viewportObjects = [];
    if (items.isEmpty) {
      renderedMesh = null;
      return;
    }
    final v = Float32List(
      items.fold(0, (n, o) => n + (o.printable ? o.mesh.vertices.length : 0)),
    );
    var cursor = 0;
    for (final o in items) {
      final p = o.transformed();
      final pivot = o.transformPivot;
      final bounds = List<double>.filled(6, 0);
      for (var k = 0; k < 3; k++) {
        bounds[k] = double.infinity;
        bounds[k + 3] = double.negativeInfinity;
      }
      for (var i = 0; i < p.length; i++) {
        final k = i % 3;
        bounds[k] = math.min(bounds[k], p[i]);
        bounds[k + 3] = math.max(bounds[k + 3], p[i]);
      }
      _viewportObjects.add({
        'id': o.id,
        'name': o.name,
        'volumeType': o.volumeType,
        'paint': o.paintJson,
        'start': cursor ~/ 3,
        'count': o.printable ? o.mesh.triangleCount * 3 : 0,
        'filament': o.filament,
        'pivot': [
          pivot[0] - printer.bed / 2,
          pivot[1] - printer.depth / 2,
          pivot[2],
        ],
        'rotation': o.rotation,
        'bounds': [
          for (var k = 0; k < 6; k++)
            bounds[k] -
                (k % 3 == 0
                    ? printer.bed / 2
                    : k % 3 == 1
                    ? printer.depth / 2
                    : 0),
        ],
      });
      if (!o.printable) continue;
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

  List<Map<String, Object?>> _viewportObjects = [];
  List<Map<String, Object?>> get viewportObjects => _viewportObjects;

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
    objects = objects.map((o) => o.copyWith(layerProfile: const [])).toList();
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
    overrides = {...overrides}
      ..removeWhere(
        (key, _) =>
            processKeys.contains(key) ||
            (preset['config'] as Map).containsKey(key),
      );
    if (preset['user'] == true &&
        (preset['config'] as Map).containsKey('enable_prime_tower')) {
      overrides['enable_prime_tower'] =
          preset['config']['enable_prime_tower'] as String;
    } else if (filamentNames.length > 1) {
      overrides['enable_prime_tower'] = '1';
    }
    _changed();
    await _run('Loading preset …', _refreshSchema);
  }

  Future<void> setFilament(Map<String, dynamic> preset, int index) async {
    if (busy || index < 0 || index > 15) return;
    await _run('Loading filament …', () async {
      var current = baseProfile;
      if ((Platform.isIOS || Platform.isAndroid) &&
          overrides.keys.any(filamentKeys.contains)) {
        final effective = await _native.call({
          'operation': 'capture_preset',
          'profile': await _profileFile(),
          'settings': overrides,
          'all': true,
        });
        final settings = Map<String, dynamic>.from(effective['config'] as Map);
        current = {
          ...baseProfile,
          for (final key in filamentKeys)
            if (settings.containsKey(key)) key: settings[key],
        };
      }
      _checkpoint();
      overrides = {...overrides}
        ..removeWhere((key, _) => filamentKeys.contains(key));
      final config = Map<String, dynamic>.from(preset['config'] as Map);
      final names = [...filamentNames];
      while (names.length <= index) {
        names.add(preset['name'] as String);
      }
      names[index] = preset['name'] as String;
      final next = Map<String, dynamic>.from(current);
      final keys = {
        ...filamentKeys,
        ...config.keys.where((k) => config[k] is List),
        'filament_ids',
        'filament_colour',
      };
      for (final key in keys) {
        final supplied = config[key], existing = current[key];
        if (supplied is! List && existing is! List) continue;
        final fallback = existing is List && existing.isNotEmpty
            ? existing.first
            : supplied is List && supplied.isNotEmpty
            ? supplied.first
            : '0';
        final vector = List<Object?>.generate(
          names.length,
          (i) =>
              existing is List && i < existing.length ? existing[i] : fallback,
        );
        if (supplied is List && supplied.isNotEmpty) {
          vector[index] = supplied.first;
        }
        next[key] = vector;
      }
      final colors = List<String>.generate(
        names.length,
        (i) =>
            i == index &&
                config['filament_colour'] is List &&
                (config['filament_colour'] as List).isNotEmpty
            ? config['filament_colour'][0] as String
            : (current['filament_colour'] is List &&
                  i < (current['filament_colour'] as List).length)
            ? current['filament_colour'][i] as String
            : ['#40BF6B', '#408CE6', '#F29D33', '#C74FAB'][i % 4],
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
      if (names.length > 1) {
        overrides = {...overrides, 'enable_prime_tower': '1'};
      }
      _changed();
      await _refreshSchema();
    });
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
        .map(
          (o) => o.copyWith(
            filament: o.filament > count ? 1 : o.filament,
            paint: {
              ...o.paint,
              if (o.paint.containsKey('material'))
                'material': {
                  for (final e in o.paint['material']!.entries)
                    e.key: e.value > count ? 1 : e.value,
                },
            },
          ),
        )
        .toList();
    _changed();
    await _run('Removing filament …', _refreshSchema);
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
      processKeys = (data['processKeys'] as List? ?? []).cast<String>().toSet();
      values = Map<String, String>.from(data['values'] as Map);
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> saveUserPreset(
    String name, {
    bool filament = false,
    int slot = 0,
  }) async {
    final label = name.trim();
    if (busy || _userLibrary == null) return;
    if (label.isEmpty || label.length > 80) {
      error = 'A preset name must contain 1 to 80 characters.';
      notifyListeners();
      return;
    }
    await _run('Saving user preset …', () async {
      final result = await _native.call({
        'operation': 'capture_preset',
        'profile': await _profileFile(),
        'settings': overrides,
        'filament': filament,
        'slot': slot,
      });
      final kind = filament ? 'filament' : 'process';
      final same = userPresets
          .where(
            (p) =>
                p['kind'] == kind &&
                p['name'] == label &&
                (p['compatible'] as List).contains(printer.presetName),
          )
          .firstOrNull;
      final preset = <String, dynamic>{
        'id': same?['id'] ?? _id(),
        'name': label,
        'kind': kind,
        'compatible': [printer.presetName],
        'config': result['config'],
        'user': true,
      };
      final next = [
        ...userPresets.where((p) => p['id'] != preset['id']),
        preset,
      ];
      await _userLibrary!.write(next);
      userPresets = next;
      status = 'User preset saved';
    });
  }

  Future<void> deleteUserPreset(String id) async {
    if (busy || _userLibrary == null) return;
    await _run('Removing user preset …', () async {
      final next = userPresets.where((p) => p['id'] != id).toList();
      await _userLibrary!.write(next);
      userPresets = next;
      status = 'User preset removed';
    });
  }

  Future<String?> exportUserPresets() async {
    final file = File(
      '${(await getTemporaryDirectory()).path}/Bambu-Studio-iPad-Presets.json',
    );
    await file.writeAsString(UserPresets.encode(userPresets));
    return file.path;
  }

  Future<void> importUserPresets() async {
    if (busy || _userLibrary == null) return;
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(
          label: 'iPad user presets',
          extensions: ['json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null) return;
    await _run('Importing user presets …', () async {
      if (await file.length() > 8 * 1024 * 1024) {
        throw const FormatException('The preset library is too large.');
      }
      final incoming = UserPresets.decode(await file.readAsString());
      // Import as independent copies; never overwrite existing presets silently.
      final next = [
        ...userPresets,
        for (final p in incoming) {...p, 'id': _id()},
      ];
      await _userLibrary!.write(next);
      userPresets = next;
      status = '${incoming.length} user presets imported';
    });
  }

  Future<void> adaptiveLayers({double quality = .5, int smoothing = 0}) async {
    final object = selection;
    if (busy || object == null) return;
    await _run('Calculating adaptive layer heights …', () async {
      final temp = await (await getTemporaryDirectory()).createTemp(
        'adaptive-',
      );
      try {
        final file = File('${temp.path}/model.stl');
        await file.writeAsBytes(await compute(_orientationInput, object));
        final data = await _native.call({
          'operation': 'adaptive_layers',
          'path': file.path,
          'profile': await _profileFile(),
          'settings': overrides,
          'objectSettings': object.overrides,
          'filament': object.filament,
          'quality': quality,
          'smooth': smoothing,
        });
        final profile = (data['profile'] as List)
            .map((v) => (v as num).toDouble())
            .toList();
        _checkpoint();
        _replace(
          object.copyWith(
            layerRanges: const [],
            layerProfile: List.unmodifiable(profile),
          ),
        );
        _changed();
        status = 'Adaptive layer heights calculated';
      } finally {
        await temp.delete(recursive: true);
      }
    });
  }

  void resetLayerProfile() {
    if (busy || selection == null) return;
    _checkpoint();
    _replace(
      selection!.copyWith(layerRanges: const [], layerProfile: const []),
    );
    _changed();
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
    final old = objects.where((o) => o.id == item.id).firstOrNull;
    if (old != null &&
        old.parentId == null &&
        (!listEquals(old.position, item.position) ||
            !listEquals(old.rotation, item.rotation) ||
            !listEquals(old.scale, item.scale) ||
            old.plate != item.plate)) {
      objects = [
        for (final o in objects)
          if (o.parentId == old.id)
            followParent(o, old, item).copyWith(plate: item.plate)
          else
            o,
      ];
    }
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
    if (o.parentId != null && plate != null && plate != o.plate) {
      error =
          'Move additional volumes to another plate together with their parent object.';
      notifyListeners();
      return;
    }
    _checkpoint();
    final edited = o.copyWith(
      name: name,
      position: position,
      rotation: rotation,
      scale: scale,
      printable: printable,
      plate: plate,
      filament: filament,
    );
    _replace(edited);
    _changed();
  }

  /// The viewport previews the drag locally, then commits one undoable move.
  /// A scene revision prevents a delayed gesture from changing a newer project.
  bool moveObjectOnPlate(String id, double dx, double dy, int sceneRevision) {
    if (_disposed ||
        busy ||
        revision != sceneRevision ||
        !dx.isFinite ||
        !dy.isFinite ||
        (dx.abs() < .0001 && dy.abs() < .0001)) {
      return false;
    }
    final object = objects.where((o) => o.id == id).firstOrNull;
    if (object == null || object.plate != activePlate || !object.printable) {
      return false;
    }
    _checkpoint();
    final moving = selectedIds.contains(id)
        ? selectedIds
        : {
            id,
            for (final o in objects)
              if (o.parentId == id) o.id,
          };
    for (final item in plateObjects.where((o) => moving.contains(o.id))) {
      _replace(
        item.copyWith(
          position: [
            item.position[0] + dx,
            item.position[1] + dy,
            item.position[2],
          ],
        ),
      );
    }
    if (!_selectedIds.contains(id)) selectedId = id;
    _changed();
    return true;
  }

  bool transformObject(
    String id,
    TransformTool tool,
    List<double> delta,
    int sceneRevision,
  ) => transformSelection({id}, tool, delta, sceneRevision);

  /// Commit the captured selection atomically, including non-printable parts.
  /// Selection changes do not increment revision, so compare both independently.
  bool transformSelection(
    Set<String> ids,
    TransformTool tool,
    List<double> delta,
    int sceneRevision,
  ) {
    final selected = objects.where((o) => ids.contains(o.id)).toList();
    if (_disposed ||
        busy ||
        revision != sceneRevision ||
        ids.isEmpty ||
        !setEquals(ids, selectedIds) ||
        selected.length != ids.length ||
        selected.any((o) => o.plate != activePlate) ||
        tool == TransformTool.none ||
        delta.length != 3 ||
        delta.every(
          (v) => (v - (tool == TransformTool.scale ? 1 : 0)).abs() < .000001,
        )) {
      return false;
    }
    try {
      final changed = transformObjects(selected, tool, delta);
      for (final next in changed) {
        if (next.position.any((v) => !v.isFinite || v.abs() > 100000) ||
            next.rotation.any((v) => !v.isFinite) ||
            next.scale.any(
              (v) => !v.isFinite || v.abs() < .0001 || v.abs() > 1000,
            )) {
          return false;
        }
      }
      _checkpoint();
      final replacements = {for (final next in changed) next.id: next};
      objects = [
        for (final object in objects) replacements[object.id] ?? object,
      ];
      _changed();
      return true;
    } on FormatException {
      return false;
    }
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
        throw const FormatException('Invalid or overlapping height ranges.');
      }
      last = r[1];
    }
    _checkpoint();
    _replace(
      selection!.copyWith(
        layerRanges: ranges.map((r) => List<double>.unmodifiable(r)).toList(),
        layerProfile: const [],
      ),
    );
    _changed();
  }

  void ground() {
    _editSelection(
      (items) => items.map((o) => o.grounded()).toList(),
      assemblies: true,
    );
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
    if (busy || !hasSelection) return;
    _pasteObjects(selectedObjects);
  }

  void copySelection({bool cut = false}) {
    if (busy || !hasSelection) return;
    _clipboard = List.unmodifiable(selectedObjects);
    if (cut) {
      remove();
    } else {
      status = '${_clipboard.length} objects copied';
      notifyListeners();
    }
  }

  void pasteSelection() {
    if (canPaste) _pasteObjects(_clipboard);
  }

  void _pasteObjects(List<SceneObject> source) {
    if (source.isEmpty) return;
    if (source.any(
      (o) =>
          o.parentId != null &&
          !source.any((p) => p.id == o.parentId) &&
          !objects.any((p) => p.id == o.parentId && p.plate == activePlate),
    )) {
      error = 'Copy additional volumes with their parent object.';
      notifyListeners();
      return;
    }
    if ([...objects, ...source].fold(0, (n, o) => n + o.mesh.triangleCount) >
        600000) {
      error = 'The project exceeds 600,000 triangles.';
      notifyListeners();
      return;
    }
    final copyIds = {for (final o in source) o.id: _id()};
    final copies = [
      for (final o in source)
        o.copyWith(
          id: copyIds[o.id],
          parentId: copyIds[o.parentId] ?? o.parentId,
          name: '${o.name} copy',
          plate: activePlate,
          position: [o.position[0] + 10, o.position[1] + 10, o.position[2]],
        ),
    ];
    _checkpoint();
    objects = [...objects, ...copies];
    _selectedIds = copies.map((o) => o.id).toSet();
    _selectedId = copies.first.id;
    _changed();
  }

  void _editSelection(
    List<SceneObject> Function(List<SceneObject>) edit, {
    bool assemblies = false,
  }) {
    if (busy || !hasSelection) return;
    try {
      final next = edit(
        assemblies
            ? selectedObjects
                  .where(
                    (o) =>
                        o.parentId == null || !selectedIds.contains(o.parentId),
                  )
                  .toList()
            : selectedObjects,
      );
      _checkpoint();
      for (final o in next) {
        _replace(o);
      }
      _changed();
    } on FormatException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  void alignSelection(int axis, int edge) => _editSelection(
    (items) => alignObjects(items, axis, edge),
    assemblies: true,
  );
  void distributeSelection(int axis) => _editSelection(
    (items) => distributeObjects(items, axis),
    assemblies: true,
  );
  void moveSelectionToPlate(int plate) {
    if (plate < 0 || plate >= plates.length || plate == activePlate) return;
    if (selectedObjects.any(
      (o) => o.parentId != null && !selectedIds.contains(o.parentId),
    )) {
      error = 'Include the parent object in the selection.';
      notifyListeners();
      return;
    }
    _editSelection(
      (items) => items.map((o) => o.copyWith(plate: plate)).toList(),
    );
    selectedId = null;
    notifyListeners();
  }

  void centerSelection() => _editSelection((items) {
    final b = selectionBounds(items), a = usableArea;
    return transformObjects(items, TransformTool.move, [
      (a[0] + a[2] - b[0] - b[3]) / 2,
      (a[1] + a[3] - b[1] - b[4]) / 2,
      -b[2],
    ]);
  });
  void scaleSelectionBy(double factor) => _editSelection((items) {
    if (!factor.isFinite || factor <= 0) {
      throw const FormatException('Invalid scale.');
    }
    return transformObjects(items, TransformTool.scale, List.filled(3, factor));
  });
  void fitSelection() => _editSelection((items) {
    final b = selectionBounds(items), a = usableArea;
    final factor = [
      (a[2] - a[0] - 16) / (b[3] - b[0]),
      (a[3] - a[1] - 16) / (b[4] - b[1]),
      (printer.height - 2) / (b[5] - b[2]),
    ].reduce(math.min);
    final scaled = transformObjects(
      items,
      TransformTool.scale,
      List.filled(3, factor),
    );
    final box = selectionBounds(scaled);
    final next = transformObjects(scaled, TransformTool.move, [
      (a[0] + a[2] - box[0] - box[3]) / 2,
      (a[1] + a[3] - box[1] - box[4]) / 2,
      -box[2],
    ]);
    if (next.any((o) {
      final p = o.bounds;
      return exclusionAreas.any(
        (e) => _overlap([p[0], p[1], p[3], p[4]], e, 2),
      );
    })) {
      throw const FormatException(
        'The fitted model touches a restricted bed area. Scale it manually.',
      );
    }
    return next;
  });

  void remove() {
    if (busy || !hasSelection) return;
    _checkpoint();
    objects = objects.where((o) => !selectedIds.contains(o.id)).toList();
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
      throw const FormatException('The project exceeds 600,000 triangles.');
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
    plates = [...plates, 'Plate ${plates.length + 1}'];
    activePlate = plates.length - 1;
    selectedId = null;
    _changed();
  }

  void selectPlate(int i) {
    if (busy || i < 0 || i >= plates.length || i == activePlate) return;
    activePlate = i;
    selectedId = plateObjects.firstOrNull?.id;
    revision++;
    _render();
    final result = plateSlices[i];
    output = result?.gcode;
    printPackage = result?.package;
    toolpath = null;
    error = null;
    notifyListeners();
    if (result != null) _restorePreview(i, result);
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
    lockedPlates = {
      for (final i in lockedPlates)
        if (i != activePlate) i > activePlate ? i - 1 : i,
    };
    activePlate = math.min(activePlate, plates.length - 1);
    selectedId = plateObjects.firstOrNull?.id;
    _changed();
  }

  void clearPlate() {
    if (busy || plateObjects.isEmpty) return;
    _checkpoint();
    objects = objects.where((o) => o.plate != activePlate).toList();
    selectedId = null;
    _changed();
  }

  void configurePlate({String? name, bool? locked}) {
    if (busy) return;
    final label = name?.trim() ?? plates[activePlate];
    final lock = locked ?? plateLocked;
    if (label.isEmpty ||
        label.length > 80 ||
        (label == plates[activePlate] && lock == plateLocked)) {
      return;
    }
    _checkpoint();
    plates = [...plates]..[activePlate] = label;
    lockedPlates = {...lockedPlates};
    if (lock) {
      lockedPlates.add(activePlate);
    } else {
      lockedPlates.remove(activePlate);
    }
    _changed();
  }

  void movePlate(int destination) {
    if (busy ||
        destination < 0 ||
        destination >= plates.length ||
        destination == activePlate) {
      return;
    }
    _checkpoint();
    final order = List.generate(plates.length, (i) => i);
    order.insert(destination, order.removeAt(activePlate));
    final indices = {for (var i = 0; i < order.length; i++) order[i]: i};
    plates = order.map((i) => plates[i]).toList();
    objects = objects.map((o) => o.copyWith(plate: indices[o.plate]!)).toList();
    lockedPlates = lockedPlates.map((i) => indices[i]!).toSet();
    activePlate = destination;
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
      area[0] = math.max(
        area[0],
        points.map((p) => p[0] - printer.originX).reduce(math.min),
      );
      area[1] = math.max(
        area[1],
        points.map((p) => p[1] - printer.originY).reduce(math.min),
      );
      area[2] = math.min(
        area[2],
        points.map((p) => p[0] - printer.originX).reduce(math.max),
      );
      area[3] = math.min(
        area[3],
        points.map((p) => p[1] - printer.originY).reduce(math.max),
      );
    }
    return area;
  }

  List<List<double>> get exclusionAreas {
    final result = <List<double>>[];
    for (final key in ['bed_exclude_area', 'wrapping_exclude_area']) {
      final raw = baseProfile[key];
      final points = (raw is List ? raw : [?raw])
          .expand((p) => '$p'.split(','))
          .map((p) => p.split('x').map(double.parse).toList())
          .toList();
      if (points.isNotEmpty) {
        result.add([
          points.map((p) => p[0] - printer.originX).reduce(math.min),
          points.map((p) => p[1] - printer.originY).reduce(math.min),
          points.map((p) => p[0] - printer.originX).reduce(math.max),
          points.map((p) => p[1] - printer.originY).reduce(math.max),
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
    if (busy || plateLocked || plateObjects.isEmpty) return;
    _checkpoint();
    final area = usableArea,
        excluded = exclusionAreas,
        occupied = <List<double>>[];
    for (final old in plateObjects.where(
      (o) => o.printable && o.parentId == null,
    )) {
      final o = old.grounded(), b = o.bounds, w = b[3] - b[0], d = b[4] - b[1];
      List<double>? spot;
      for (
        double y = area[1] + 8;
        y + d <= area[3] - 8 && spot == null;
        y += 8
      ) {
        for (double x = area[0] + 8; x + w <= area[2] - 8; x += 8) {
          final rect = [x, y, x + w, y + d];
          if (!printer.containsRect(rect)) continue;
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
            'Not all objects fit in the usable build volume. Add another plate.';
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
        for (final o in plateObjects.where(
          (o) => o.printable && o.parentId == null,
        )) {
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

  Future<void> autoOrient() async {
    if (!canAutoOrient) return;
    final items = plateObjects
        .where((o) => o.printable && o.parentId == null)
        .toList();
    final sceneRevision = revision;
    _cancel = false;
    orienting = true;
    progress = 0;
    await _run('Automatically orienting objects …', () async {
      Directory? temp;
      try {
        temp = await (await getTemporaryDirectory()).createTemp('orient-');
        final profile = await _profileFile();
        final replacements = <String, SceneObject>{};
        for (var i = 0; i < items.length; i++) {
          if (_cancel || _disposed) break;
          final object = items[i];
          status = 'Orienting ${i + 1}/${items.length}: ${object.name}';
          notifyListeners();
          final file = File('${temp.path}/object-$i.stl');
          await file.writeAsBytes(await compute(_orientationInput, object));
          if (_cancel || _disposed) break;
          final result = await _native.call({
            'operation': 'orient',
            'path': file.path,
            'profile': profile,
            'settings': overrides,
            'rotation': object.rotation,
            if (object.overrides.containsKey('support_threshold_angle'))
              'overhangAngle': double.parse(
                object.overrides['support_threshold_angle']!,
              ),
          });
          if (_cancel || _disposed) break;
          final rotation = (result['rotation'] as List)
              .map((v) => (v as num).toDouble())
              .toList();
          final position = await compute(_orientationPosition, (
            object,
            rotation,
          ));
          replacements[object.id] = object.copyWith(
            rotation: rotation,
            position: position,
          );
          progress = (i + 1) / items.length;
          notifyListeners();
        }
        if (_cancel || _disposed || revision != sceneRevision) {
          status = 'Orientation cancelled';
          return;
        }
        // Commit all results together, so cancellation/failure leaves the scene
        // intact and one Undo restores every object and its original settings.
        _checkpoint();
        objects = [
          for (final object in objects)
            replacements[object.id] ??
                (object.parentId != null &&
                        replacements.containsKey(object.parentId)
                    ? followParent(
                        object,
                        objects.firstWhere((o) => o.id == object.parentId),
                        replacements[object.parentId]!,
                      )
                    : object),
        ];
        _changed();
        status = placementErrors.isEmpty
            ? 'Objects oriented'
            : 'Objects oriented · Check the build volume';
      } finally {
        orienting = false;
        progress = 0;
        if (temp != null) await temp.delete(recursive: true);
      }
    });
  }

  List<String> get placementErrors => placementErrorsFor(activePlate);

  List<String> placementErrorsFor(int plate) {
    final result = <String>[];
    final items = printableObjects(plate).where((o) => o.volumeType == 'part');
    for (final o in items) {
      final b = o.bounds, area = usableArea;
      if (!printer.containsRect([b[0], b[1], b[3], b[4]]) ||
          b[0] < area[0] - .01 ||
          b[1] < area[1] - .01 ||
          b[2] < -.01 ||
          b[3] > area[2] + .01 ||
          b[4] > area[3] + .01 ||
          b[5] > printer.height + .01) {
        result.add('${o.name}: outside the build volume');
      }
      if (exclusionAreas.any((e) => _overlap([b[0], b[1], b[3], b[4]], e, 2))) {
        result.add('${o.name}: in a restricted bed area');
      }
    }
    return result;
  }

  Future<void> addVolume(
    String kind, {
    String shape = 'cube',
    double size = 10,
    double height = 10,
  }) async {
    final parent = selection;
    if (busy || parent == null || parent.parentId != null) return;
    if (![
      'part',
      'negative',
      'modifier',
      'supportEnforcer',
      'supportBlocker',
    ].contains(kind)) {
      return;
    }
    await _run('Creating additional volume …', () async {
      final temp = await (await getTemporaryDirectory()).createTemp('volume-');
      try {
        final data = await _native.call({
          'operation': 'geometry',
          'action': shape,
          'size': size,
          'height': height,
          'directory': temp.path,
        });
        final raw = (data['objects'] as List).first;
        final mesh = await compute(_parseStl, (
          await File(raw['path'] as String).readAsBytes(),
          kind,
        ));
        if (objects.fold(0, (n, o) => n + o.mesh.triangleCount) +
                mesh.triangleCount >
            600000) {
          throw const FormatException('The project exceeds 600,000 triangles.');
        }
        final centre = parent.transformPivot;
        final child = SceneObject(
          id: _id(),
          name: volumeLabels[kind]!,
          mesh: mesh,
          parentId: parent.id,
          volumeType: kind,
          plate: parent.plate,
          filament: kind == 'part' ? parent.filament : 0,
          position: [centre[0], centre[1], centre[2] - mesh.dimensions[2] / 2],
          overrides: kind == 'modifier'
              ? const {'sparse_infill_density': '50%'}
              : const {},
        );
        _checkpoint();
        objects = [...objects, child];
        selectedId = child.id;
        if (kind == 'supportEnforcer') {
          overrides = {...overrides, 'enable_support': '1'};
        }
        _changed();
      } finally {
        await temp.delete(recursive: true);
      }
    });
  }

  static const volumeLabels = {
    'part': 'Part',
    'negative': 'Negative volume',
    'modifier': 'Parameter modifier',
    'supportEnforcer': 'Support enforcer',
    'supportBlocker': 'Support blocker',
  };
  void changeVolumeType(String kind) {
    final object = selection;
    if (busy ||
        object == null ||
        object.parentId == null ||
        !volumeLabels.containsKey(kind)) {
      return;
    }
    _checkpoint();
    _replace(object.copyWith(volumeType: kind, paint: const {}));
    if (kind == 'supportEnforcer') {
      overrides = {...overrides, 'enable_support': '1'};
    }
    _changed();
  }

  Future<void> geometryAction(
    String action, {
    String? otherId,
    double size = 20,
    double height = 20,
    double? z,
    int? triangles,
    String text = '',
    Map<String, Object?> options = const {},
  }) async {
    if (busy) return;
    final original = selection;
    final create = ['cube', 'sphere', 'cylinder', 'text'].contains(action);
    if (!create && original == null) return;
    if (!create &&
        (original!.parentId != null || hasAttachments(original.id))) {
      error =
          'Geometry tools require a parent object without additional volumes. Additional volumes can still be transformed individually.';
      notifyListeners();
      return;
    }
    await _run('Calculating geometry …', () async {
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
          ...options,
          'triangles': ?triangles,
        };
        if (!create) {
          final input = File('${temp.path}/input.stl');
          await input.writeAsBytes(binaryStl(original!.transformed()));
          request['path'] = input.path;
          if (z != null) request['z'] = z;
        }
        if (otherId != null) {
          final other = objects.firstWhere((o) => o.id == otherId);
          if (other.parentId != null || hasAttachments(other.id)) {
            throw const FormatException(
              'Boolean operations require two parent objects without additional volumes.',
            );
          }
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
          throw const FormatException('The project exceeds 600,000 triangles.');
        }
        _checkpoint();
        objects = [...retained, ...generated];
        selectedId = generated.first.id;
        _changed();
        status = 'Geometry updated';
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
          label: '3D models and projects',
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
    await _run('Import models', () async {
      final temp = await getTemporaryDirectory();
      for (final file in files) {
        if (await file.length() > 100 * 1024 * 1024) {
          throw const FormatException('Files must not exceed 100 MB.');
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
            throw const FormatException('Invalid build plates.');
          }
          final importedIds = {
            for (final raw in result['objects'] as List)
              if (raw['id'] is String) raw['id'] as String: _id(),
          };
          for (final raw in result['objects'] as List) {
            if (raw['parentId'] != null &&
                !importedIds.containsKey(raw['parentId'])) {
              throw const FormatException(
                'The parent object of a volume is missing.',
              );
            }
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
                throw const FormatException('Invalid object coordinates.');
              }
              return v;
            }

            final index = tablet == null ? activePlate : raw['plate'] as int;
            if (index < 0 || index >= names.length) {
              throw const FormatException('Invalid object plate.');
            }
            final position = tablet != null
                ? vector('position', [0, 0, 0])
                : file.name.toLowerCase().endsWith('.3mf')
                ? vector('center', [printer.bed / 2, printer.depth / 2, 0])
                : [printer.bed / 2, printer.depth / 2, 0.0];
            loaded.add(
              SceneObject(
                id: importedIds[raw['id']] ?? _id(),
                parentId: raw['parentId'] == null
                    ? null
                    : importedIds[raw['parentId']],
                volumeType: raw['volumeType'] as String? ?? 'part',
                paint: SceneObject.readPaint(raw['paint'], mesh.triangleCount),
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
                layerProfile: (raw['layerProfile'] as List? ?? [])
                    .map((v) => (v as num).toDouble())
                    .toList(),
                overrides: Map<String, String>.from(
                  raw['settings'] as Map? ?? {},
                ),
              ),
            );
          }
          if (loaded.fold(0, (n, o) => n + o.mesh.triangleCount) > 600000) {
            throw const FormatException(
              'The project exceeds 600,000 triangles.',
            );
          }
          for (final object in loaded) {
            if (![
                  'part',
                  'negative',
                  'modifier',
                  'supportEnforcer',
                  'supportBlocker',
                ].contains(object.volumeType) ||
                (object.parentId == null && object.volumeType != 'part') ||
                (object.parentId != null &&
                    !loaded.any(
                      (p) =>
                          p.id == object.parentId &&
                          p.parentId == null &&
                          p.plate == object.plate,
                    ))) {
              throw const FormatException('Invalid volume assignment.');
            }
          }
          _checkpoint();
          if (tablet != null) {
            final profile = PrinterProfile.values
                .where((p) => p.id == tablet['printer'])
                .firstOrNull;
            if (profile == null) {
              throw const FormatException(
                'Unknown printer preset in the project.',
              );
            }
            printer = profile;
            plates = names;
            final locks = tablet['lockedPlates'];
            lockedPlates = (locks is List ? locks : const [])
                .whereType<int>()
                .where((i) => i >= 0 && i < names.length)
                .toSet();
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
          status = tablet != null ? 'Project opened' : 'Geometry imported';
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

  Future<void> slice() => _slicePlates([
    if (plateObjects.any((o) => o.printable && o.parentId == null)) activePlate,
  ]);

  Future<void> sliceAll() => _slicePlates([
    for (var i = 0; i < plates.length; i++)
      if (objects.any((o) => o.plate == i && o.printable)) i,
  ]);

  Future<void> _slicePlates(List<int> indices) async {
    if (busy || indices.isEmpty) return;
    final problems = [
      for (final i in indices)
        for (final issue in placementErrorsFor(i)) '${plates[i]}: $issue',
    ];
    if (problems.isNotEmpty) {
      error = problems.join('\n');
      notifyListeners();
      return;
    }
    slicing = true;
    _cancel = false;
    progress = 0;
    for (final i in indices) {
      plateSlices.remove(i);
    }
    if (indices.contains(activePlate)) {
      output = null;
      printPackage = null;
      toolpath = null;
    }
    var completed = 0;
    try {
      await _run('Slicing build plates …', () async {
        final profile = await _profileFile();
        final dir = await getApplicationDocumentsDirectory();
        for (final index in indices) {
          if (_cancel || _disposed) throw SlicingCancelled();
          status =
              '${plates[index]} · Slicing ${completed + 1}/${indices.length} …';
          notifyListeners();
          final items = printableObjects(index);
          final vertices = await compute(_merge, items);
          var offset = 0;
          final parts = <Map<String, Object?>>[];
          for (final item in items) {
            parts.add(item.metadata(offset));
            offset += item.mesh.triangleCount;
          }
          if (_cancel || _disposed) throw SlicingCancelled();
          final path = '${dir.path}/plate-${index + 1}-${_id()}.gcode';
          final data = {
            'objects': parts,
            if (printer.isBambu) 'package_path': '$path.3mf',
            'origin': [printer.originX, printer.originY],
            'layer_height':
                double.tryParse(setting('layer_height')) ??
                printer.defaultLayer,
            'walls': int.tryParse(setting('wall_loops')) ?? 2,
            'infill':
                int.tryParse(
                  setting('sparse_infill_density').replaceAll('%', ''),
                ) ??
                15,
            'supports': setting('enable_support') == '1',
            'overrides': overrides,
          };
          await _slicer.slice(vertices, profile, jsonEncode(data), path, (p) {
            progress = (completed + p) / indices.length;
            notifyListeners();
          });
          if (_cancel || _disposed) throw SlicingCancelled();
          final target = await _previewFile(path);
          final preview = await compute(
            _parsePreview,
            await File(target).readAsString(),
          );
          if (_cancel || _disposed) throw SlicingCancelled();
          plateSlices[index] = PlateSlice(
            path,
            printer.isBambu ? '$path.3mf' : null,
            target,
            preview.seconds,
          );
          if (index == activePlate) {
            output = path;
            printPackage = printer.isBambu ? '$path.3mf' : null;
            toolpath = preview;
            previewFirstLayer = 0;
            previewLayer = math.max(0, preview.layers.length - 1);
          }
          completed++;
          progress = completed / indices.length;
          notifyListeners();
        }
        if (plateSlices[activePlate] == null) {
          activePlate = indices.first;
          selectedId = plateObjects.firstOrNull?.id;
          revision++;
          _render();
          await _restorePreview(activePlate, plateSlices[activePlate]!);
        }
        selectedTab = 1;
        status = completed == 1
            ? 'Print file is ready'
            : '$completed build plates are ready';
      });
    } finally {
      slicing = false;
      if (_cancel) {
        status =
            'Slicing cancelled · $completed/${indices.length} plates complete';
      }
      notifyListeners();
    }
  }

  Future<String> _previewFile(String path) async {
    final directory = await getTemporaryDirectory();
    final target = '${directory.path}/preview-${_id()}.json';
    await _native.call({
      'operation': 'preview',
      'path': path,
      'output': target,
    });
    return target;
  }

  Future<void> _loadPreview(String path) async {
    final target = await _previewFile(path);
    toolpath = await compute(_parsePreview, await File(target).readAsString());
    previewFirstLayer = 0;
    previewLayer = math.max(0, toolpath!.layers.length - 1);
  }

  Future<void> _restorePreview(int plate, PlateSlice result) async {
    final version = revision;
    try {
      final data = await compute(
        _parsePreview,
        await File(result.preview).readAsString(),
      );
      if (_disposed ||
          revision != version ||
          activePlate != plate ||
          plateSlices[plate] != result) {
        return;
      }
      output = result.gcode;
      printPackage = result.package;
      toolpath = data;
      previewFirstLayer = 0;
      previewLayer = math.max(0, data.layers.length - 1);
    } catch (e) {
      if (_disposed || revision != version || activePlate != plate) return;
      plateSlices.remove(plate);
      output = null;
      printPackage = null;
      toolpath = null;
      error = 'Preview is no longer available. Slice this plate again.';
    }
    notifyListeners();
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
    await _run('Open G-code …', () async {
      if (await file.length() > 100 * 1024 * 1024) {
        throw const FormatException('G-code must not exceed 100 MB.');
      }
      final dir = await getApplicationDocumentsDirectory();
      final local = File('${dir.path}/import-${_id()}.gcode');
      await local.writeAsBytes(await file.readAsBytes());
      printPackage = null;
      await _loadPreview(local.path);
      output = local.path;
      selectedTab = 1;
      status = 'G-code opened';
    });
  }

  Future<String?> saveProject() async {
    if (busy || objects.isEmpty) return null;
    String? saved;
    await _run('Saving project …', () async {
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
            'id': o.id,
            'parentId': ?o.parentId,
            'volumeType': o.volumeType,
            'paint': o.paintJson,
            'name': o.name,
            'filament': o.filament,
            'settings': o.overrides,
            'layerRanges': o.layerRanges,
            'layerProfile': o.layerProfile,
          });
        }
        await _native.call({
          'operation': 'project',
          'path': path,
          'profile': await _profileFile(),
          'settings': overrides,
          'objects': entries,
          'tablet': {
            'version': 2,
            'name': projectName,
            'plates': plates,
            'lockedPlates': lockedPlates.toList()..sort(),
            'activePlate': activePlate,
            'printer': printer.id,
            'profile': baseProfile,
            'settings': overrides,
            'objects': [
              for (final o in objects)
                {
                  'id': o.id,
                  'parentId': ?o.parentId,
                  'volumeType': o.volumeType,
                  'paint': o.paintJson,
                  'name': o.name,
                  'plate': o.plate,
                  'filament': o.filament,
                  'printable': o.printable,
                  'position': o.position,
                  'rotation': o.rotation,
                  'scale': o.scale,
                  'settings': o.overrides,
                  'layerRanges': o.layerRanges,
                  'layerProfile': o.layerProfile,
                },
            ],
          },
        });
        projectPath = saved = path;
        status = '3MF saved';
      } finally {
        await temp.delete(recursive: true);
      }
    });
    return saved;
  }

  Future<String?> exportStl() async {
    final items = printableObjects(activePlate);
    if (items.any((o) => o.volumeType != 'part')) {
      error =
          'This project contains additional volumes. Save as 3MF to preserve cutouts and local settings.';
      notifyListeners();
      return null;
    }
    if (items.isEmpty) return null;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/plate.stl');
    await file.writeAsBytes(binaryStl(await compute(_merge, items)));
    return file.path;
  }

  void cancel() {
    _cancel = true;
    if (!orienting) _slicer.cancel();
    status = orienting
        ? 'Orientation will be cancelled after the current object …'
        : 'Cancelling …';
    notifyListeners();
  }

  void newProject() {
    if (busy) return;
    _checkpoint();
    objects = [];
    plates = ['Plate 1'];
    lockedPlates = {};
    activePlate = 0;
    selectedId = null;
    projectName = 'Untitled';
    projectPath = null;
    _changed();
  }

  void setPreviewLayer(int i) {
    setPreviewRange(previewFirstLayer, i);
  }

  void setPreviewRange(int first, int last) {
    final maximum = math.max(0, (toolpath?.layers.length ?? 0) - 1);
    previewLayer = last.clamp(0, maximum);
    previewFirstLayer = first.clamp(0, previewLayer);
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
      status = 'Slicing cancelled';
    } catch (e) {
      error = e is FormatException ? e.message : e.toString();
      status = 'Operation failed';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static int _nextId = 0;
  static String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_nextId++}';
}

class PlateSlice {
  final String gcode, preview;
  final String? package;
  final double seconds;
  const PlateSlice(this.gcode, this.package, this.preview, this.seconds);
}

class _Snapshot {
  final List<SceneObject> objects;
  final List<String> plates;
  final Set<int> lockedPlates;
  final Set<String> selections;
  final int activePlate;
  final String? selection;
  final PrinterProfile printer;
  final Map<String, String> overrides;
  final Map<String, dynamic> profile;
  final String process, filament, name;
  final String? path;
  final Map<String, String> values;
  final Set<String> filamentKeys, processKeys;
  final List<Map<String, dynamic>> fields;
  _Snapshot(StudioController c)
    : objects = List.of(c.objects),
      plates = List.of(c.plates),
      lockedPlates = Set.of(c.lockedPlates),
      selections = Set.of(c._selectedIds),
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
      filamentKeys = Set.of(c.filamentKeys),
      processKeys = Set.of(c.processKeys),
      fields = List.of(c.fields);
  void restore(StudioController c) {
    c.objects = List.of(objects);
    c.plates = List.of(plates);
    c.lockedPlates = Set.of(lockedPlates);
    c.activePlate = activePlate;
    c.selectedId = selection;
    c._selectedIds = Set.of(selections);
    c.printer = printer;
    c.overrides = Map.of(overrides);
    c.baseProfile = Map.of(profile);
    c.processName = process;
    c.filamentName = filament;
    c.projectName = name;
    c.projectPath = path;
    c.values = Map.of(values);
    c.filamentKeys = Set.of(filamentKeys);
    c.processKeys = Set.of(processKeys);
    c.fields = List.of(fields);
  }
}

MeshData _parseStl((Uint8List, String) r) => MeshData.fromStl(r.$1, r.$2);
Uint8List _orientationInput(SceneObject object) =>
    binaryStl(object.transformed());
List<double> _orientationPosition((SceneObject, List<double>) request) =>
    request.$1.oriented(request.$2).position;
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
