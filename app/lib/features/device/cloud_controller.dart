import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart';
import '../../services/workspace_engine.dart';

typedef CloudCall = Future<Map<String, dynamic>> Function(Map<String, Object?>);

class CloudController extends ChangeNotifier {
  static const mobile = MethodChannel('plate_studio/mobile');
  final CloudCall call;
  CloudController({CloudCall? request})
    : call = request ?? const WorkspaceEngine(entry: 'bs_cloud').call;
  Map<String, dynamic>? _session;
  Map<String, dynamic> state = {};
  List<Map<String, dynamic>> devices = [];
  List<Map<String, dynamic>> history = [];
  int historyTotal = 0, historyOffset = 0;
  bool historyLoaded = false;
  String historyDevice = '';
  Future<void> loadHistory({String? device, int offset = 0}) => _run(() async {
    await _refreshSession();
    final filter = device ?? historyDevice;
    final result = await call({
      'operation': 'history',
      ..._credentials,
      'deviceId': filter,
      'offset': offset,
      'limit': 20,
    });
    final entries = (result['hits'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    history = entries;
    historyOffset = offset;
    historyDevice = filter;
    historyTotal = (result['total'] as num).toInt();
    historyLoaded = true;
  });
  String region = 'GLOBAL';
  String? error;
  bool busy = false, _disposed = false, _polling = false, _foreground = true;
  Timer? _timer;
  Map<String, dynamic> signingStatus = {};
  Map<String, dynamic>? pendingPrint;
  bool printing = false, _cancelPrint = false;
  String? _jobId;
  String? printMessage;
  bool get signingReady => signingStatus['ready'] == true;
  Map get transfer => state['transfer'] as Map? ?? {};
  String get transferLabel => switch (transfer['stage']) {
    'checking' => 'Drucker und Druckpaket prüfen …',
    'project' => 'Cloud-Projekt anlegen …',
    'printerCertificate' => 'Slicer-Zertifikat am Drucker bestätigen …',
    'configUpload' => 'Projektinformationen hochladen …',
    'processing' => 'Cloud verarbeitet das Projekt …',
    'modelUpload' => 'Druckdatei hochladen …',
    'dispatching' => 'Druckstart an die Cloud senden …',
    'submitted' => 'Cloud-Auftrag angenommen',
    'unknown' => 'Druckerstatus prüfen',
    'cancelled' => 'Übertragung abgebrochen',
    'failed' => 'Cloud-Übertragung fehlgeschlagen',
    _ => 'Cloud-Übertragung vorbereiten …',
  };
  bool get loggedIn => _session != null;
  String get name =>
      (_session?['profile'] as Map?)?['name'] as String? ?? 'Bambu-Konto';
  String get connection => state['connection'] as String? ?? 'disconnected';
  Map<String, Object?> get _credentials => {
    'region': region,
    'accessToken': _session?['accessToken'],
    'refreshToken': _session?['refreshToken'],
    'uid': (_session?['profile'] as Map?)?['uid'],
  };
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> restore() async {
    try {
      final saved = await mobile.invokeMethod<String>('secureRead');
      if (saved != null) {
        final value = jsonDecode(saved) as Map<String, dynamic>;
        if (value['accessToken'] is String && value['profile'] is Map) {
          _session = value;
          region = value['region'] == 'CN' ? 'CN' : 'GLOBAL';
        }
      }
    } on MissingPluginException {
      /* Unit tests and future platform adapters. */
    } catch (_) {
      error = 'Die gespeicherte Anmeldung konnte nicht gelesen werden.';
    }
    notifyListeners();
  }

  Future<void> restorePrintSettings() async {
    try {
      final saved = await mobile.invokeMethod<String>('cloudJobRead');
      if (saved != null) {
        pendingPrint = jsonDecode(saved) as Map<String, dynamic>;
      }
      await _checkSigning();
    } on MissingPluginException {
      // Future platform adapters expose the same secure-storage contract.
    } catch (_) {
      signingStatus = {
        'ready': false,
        'reason': 'Cloud-Druckdaten konnten nicht gelesen werden.',
      };
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> _readSigning() async {
    final saved = await mobile.invokeMethod<String>('signingRead');
    if (saved == null) {
      throw StateError('Bitte zuerst die drei Slicer-PEM-Dateien importieren.');
    }
    return jsonDecode(saved) as Map<String, dynamic>;
  }

  Future<void> _checkSigning() async {
    final saved = await mobile.invokeMethod<String>('signingRead');
    signingStatus = saved == null
        ? {'ready': false}
        : await call({
            'operation': 'validateSigning',
            'signing': jsonDecode(saved),
          });
  }

  Future<void> importSigningFiles() => _run(() async {
    final files = await openFiles(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Slicer-PEM-Dateien',
          extensions: ['pem'],
          uniformTypeIdentifiers: ['public.data'],
        ),
      ],
    );
    if (files.isEmpty) return;
    await storeSigningFiles(files);
  });
  // Kept separate from the picker so validation and atomic replacement can be tested.
  Future<void> storeSigningFiles(List<XFile> files) async {
    const names = {
      'slicer_cert.pem': 'certificate',
      'slicer_key.pem': 'privateKey',
      'slicer_crl.pem': 'crl',
    };
    if (files.length != 3 ||
        files.map((f) => f.name).toSet().length != 3 ||
        files.any((f) => !names.containsKey(f.name))) {
      throw StateError(
        'Wähle zusammen slicer_cert.pem, slicer_key.pem und slicer_crl.pem aus.',
      );
    }
    final pem = <String, String>{};
    for (final file in files) {
      if (await file.length() > 256 * 1024) {
        throw StateError('Eine PEM-Datei darf höchstens 256 KB groß sein.');
      }
      pem[names[file.name]!] = await file.readAsString();
    }
    final report = await call({'operation': 'validateSigning', 'signing': pem});
    if (report['ready'] != true) {
      throw StateError('${report['reason'] ?? 'Ungültige Slicer-Dateien.'}');
    }
    await mobile.invokeMethod<void>('signingWrite', jsonEncode(pem));
    signingStatus = report;
    notifyListeners();
  }

  Future<void> removeSigning() => _run(() async {
    await mobile.invokeMethod<void>('signingDelete');
    signingStatus = {};
  });

  Map<String, dynamic> telemetry(String id) => Map<String, dynamic>.from(
    ((state['devices'] as Map?)?[id] as Map?)?['print'] as Map? ?? {},
  );
  List<Map<String, dynamic>> trays(String id) {
    final result = <Map<String, dynamic>>[];
    for (final unit in (telemetry(id)['ams'] as Map?)?['ams'] as List? ?? []) {
      for (final tray in unit['tray'] as List? ?? []) {
        final a = int.tryParse('${unit['id']}'),
            t = int.tryParse('${tray['id']}');
        if (a == null || t == null || a < 0 || t < 0 || t > 3) continue;
        result.add({
          ...Map<String, dynamic>.from(tray as Map),
          'slot': a * 4 + t,
          'label': 'AMS ${a + 1} · ${t + 1}',
        });
      }
    }
    return result;
  }

  static String normalizedModel(String name) {
    var value = name
        .toUpperCase()
        .replaceAll(RegExp('[^A-Z0-9]'), '')
        .replaceFirst(RegExp('^BAMBULAB'), '');
    if (value == 'X1CARBON') value = 'X1C';
    return value;
  }

  bool deviceRunning(String id) => [
    'RUNNING',
    'PAUSE',
    'PREPARE',
    'SLICING',
  ].contains(telemetry(id)['gcode_state']);
  String? printBlockReason(Map<String, dynamic> device, String model) {
    if (!loggedIn) return 'Bitte bei Bambu Lab anmelden.';
    if (!signingReady) {
      return 'Slicer-Zertifikat und Signaturschlüssel fehlen oder sind ungültig.';
    }
    if (pendingPrint != null) {
      return 'Bitte zuerst den Status des letzten Cloud-Auftrags prüfen.';
    }
    if (device['online'] != true) return 'Der Cloud-Drucker ist offline.';
    if (normalizedModel('${device['dev_product_name'] ?? ''}') !=
        normalizedModel(model)) {
      return 'Das Druckprofil passt nicht zu diesem Cloud-Drucker.';
    }
    if (deviceRunning('${device['dev_id']}')) {
      return 'Der Drucker hat bereits einen laufenden Auftrag.';
    }
    return null;
  }

  Future<void> sendPrint({
    required String path,
    required String name,
    required Map<String, dynamic> device,
    required String printerModel,
    required List<int> amsMapping,
    required bool leveling,
    String bedType = 'auto',
  }) => _run(() async {
    final reason = printBlockReason(device, printerModel);
    if (reason != null) throw StateError(reason);
    printing = true;
    _cancelPrint = false;
    printMessage = null;
    state.remove('transfer');
    _jobId =
        '${DateTime.now().microsecondsSinceEpoch}-${math.Random.secure().nextInt(1 << 32)}';
    final jobId = _jobId!;
    Timer? transferPoll;
    try {
      await _refreshSession();
      final signing = await _readSigning();
      signingStatus = await call({
        'operation': 'validateSigning',
        'signing': signing,
      });
      if (!signingReady) throw StateError('${signingStatus['reason']}');
      if (amsMapping.any((s) => s < 0)) {
        throw StateError(
          'Bitte alle Projektfilamente einer AMS-Quelle zuordnen.',
        );
      }
      if (_cancelPrint || !_foreground || _disposed) return;
      // Journal BEFORE dispatch. A crash/background suspension cannot silently
      // turn an uncertain start into a new print on the next launch.
      pendingPrint = {
        'deviceId': device['dev_id'],
        'name': name,
        'outcome': 'unknown',
      };
      await mobile.invokeMethod<void>(
        'cloudJobWrite',
        jsonEncode(pendingPrint),
      );
      if (_cancelPrint || !_foreground || _disposed) {
        await acknowledgePrint();
        return;
      }
      transferPoll = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => poll(),
      );
      notifyListeners();
      Map<String, dynamic> result;
      try {
        result = await call({
          'operation': 'print',
          ..._credentials,
          'jobId': jobId,
          'deviceId': device['dev_id'],
          'printerModel': printerModel,
          'path': path,
          'name': name,
          'amsMapping': amsMapping,
          'bedLeveling': leveling,
          'bedType': bedType,
          'signing': signing,
        });
      } catch (_) {
        // A lost FFI/isolate result is also ambiguous. Keep the durable journal.
        throw StateError(
          'Cloud-Ergebnis nicht empfangen. Druckerstatus vor erneutem Senden prüfen.',
        );
      }
      if (result['outcome'] == 'failed' || result['outcome'] == 'cancelled') {
        await acknowledgePrint();
        throw StateError(
          '${result['reason'] ?? 'Cloud-Übertragung fehlgeschlagen.'}',
        );
      }
      pendingPrint = {...pendingPrint!, ...result};
      await mobile.invokeMethod<void>(
        'cloudJobWrite',
        jsonEncode(pendingPrint),
      );
      printMessage = result['outcome'] == 'submitted'
          ? 'Cloud-Auftrag ${result['taskId']} angenommen. Druckerrückmeldung beachten.'
          : 'Druckstart nicht eindeutig bestätigt. Prüfe den Drucker oder Bambu Handy vor einem erneuten Senden.';
      await poll();
    } finally {
      transferPoll?.cancel();
      printing = false;
      _jobId = null;
    }
  });
  Future<void> cancelPrint() async {
    _cancelPrint = true;
    if (_jobId != null) {
      await call({'operation': 'cancelPrint', 'jobId': _jobId});
    }
  }

  Future<void> acknowledgePrint() async {
    await mobile.invokeMethod<void>('cloudJobDelete');
    pendingPrint = null;
    notifyListeners();
  }

  /// Accept both official web login shapes; never accept an arbitrary URL.
  static Map<String, dynamic> parseLogin(String message) {
    final j = jsonDecode(message) as Map<String, dynamic>;
    if (!['user_login', 'user_ticket_login'].contains(j['command'])) {
      throw const FormatException('Unbekannte Anmeldeantwort');
    }
    final data = Map<String, dynamic>.from(j['data'] as Map);
    if (data['ticket'] is String && (data['ticket'] as String).isNotEmpty) {
      return {'ticket': data['ticket']};
    }
    final access = data['token'] ?? data['accessToken'] ?? data['access_token'];
    final refresh = data['refresh_token'] ?? data['refreshToken'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw const FormatException('Anmeldung enthält keine gültige Sitzung');
    }
    return {
      'accessToken': access,
      'refreshToken': refresh,
      'expiresIn':
          int.tryParse('${data['expires_in'] ?? data['expiresIn']}') ?? 3600,
    };
  }

  Future<void> login() => _run(() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final nonce = base64UrlEncode(
      List.generate(24, (_) => math.Random.secure().nextInt(256)),
    );
    final base = 'http://127.0.0.1:${server.port}/$nonce';
    final subscription = server.listen((request) async {
      final ticket = request.uri.queryParameters['ticket'];
      if (request.method != 'GET' ||
          !request.uri.path.startsWith('/$nonce/') ||
          ticket == null ||
          ticket.isEmpty ||
          ticket.length > 1024) {
        request.response.statusCode = 400;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        '<p>Anmeldung empfangen. Du kannst dieses Fenster schließen.</p>',
      );
      await request.response.close();
      await mobile.invokeMethod<void>(
        'cloudFinish',
        jsonEncode({
          'command': 'user_ticket_login',
          'data': {'ticket': ticket},
        }),
      );
    });
    String? message;
    try {
      message = await mobile
          .invokeMethod<String>('cloudLogin', {
            'region': region,
            'callbackBase': base,
          })
          .timeout(const Duration(minutes: 5));
    } finally {
      await subscription.cancel();
      await server.close(force: true);
      await mobile.invokeMethod<void>('cloudFinish');
    }

    if (message == null) return;
    var tokens = parseLogin(message);
    if (tokens.containsKey('ticket')) {
      tokens = await call({'operation': 'ticket', 'region': region, ...tokens});
    }
    final profile = await call({
      'operation': 'profile',
      'region': region,
      'accessToken': tokens['accessToken'],
    });
    _session = {
      ...tokens,
      'profile': profile,
      'region': region,
      'expiresAt':
          DateTime.now().millisecondsSinceEpoch +
          ((tokens['expiresIn'] as num?)?.toInt() ?? 3600) * 1000,
    };
    await _save();
    await _loadDevices();
  });
  Future<void> _save() =>
      mobile.invokeMethod<void>('secureWrite', jsonEncode(_session));
  Future<void> refreshDevices() => _run(_loadDevices);
  Future<void> _loadDevices() async {
    if (_session == null) return;
    await _refreshSession();
    final result = await call({'operation': 'devices', ..._credentials});
    devices = (result['devices'] as List)
        .map((d) => Map<String, dynamic>.from(d as Map))
        .toList();
    final ca = File(
      '${(await getApplicationSupportDirectory()).path}/cloud-ca.pem',
    );
    await ca.writeAsBytes(
      (await rootBundle.load('assets/cert/cloud-ca.pem')).buffer.asUint8List(),
    );
    if (!_foreground || _disposed) return;
    await call({
      'operation': 'connect',
      ..._credentials,
      'ca': ca.path,
      'devices': devices.map((d) => d['dev_id']).whereType<String>().toList(),
    });
    if (!_foreground || _disposed) {
      await call({'operation': 'disconnect'});
      return;
    }
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => poll());
    await poll();
  }

  Future<void> _refreshSession() async {
    if (_session == null) throw StateError('Bitte bei Bambu Lab anmelden.');
    if ((_session!['expiresAt'] as num? ?? 0) <
        DateTime.now().millisecondsSinceEpoch + 300000) {
      var tokens = await call({'operation': 'refresh', ..._credentials});
      if (tokens['refreshToken'] is! String ||
          (tokens['refreshToken'] as String).isEmpty) {
        tokens = {...tokens, 'refreshToken': _session!['refreshToken']};
      }
      _session = {
        ..._session!,
        ...tokens,
        'expiresAt':
            DateTime.now().millisecondsSinceEpoch +
            ((tokens['expiresIn'] as num?)?.toInt() ?? 3600) * 1000,
      };
      await _save();
    }
  }

  Future<void> poll() async {
    if (_polling || _disposed) return;
    _polling = true;
    try {
      state = await call({'operation': 'poll'});
    } catch (_) {
      error = 'Cloud-Verbindung unterbrochen.';
    } finally {
      _polling = false;
      notifyListeners();
    }
  }

  Future<void> logout() => _run(() async {
    _timer?.cancel();
    try {
      if (_session != null) {
        final result = await call({'operation': 'logout', ..._credentials});
        if (result['revoked'] != true) {
          error =
              'Lokal abgemeldet. Die Cloud konnte die Sitzung nicht bestätigen.';
        }
      }
    } catch (_) {
      error = 'Lokal abgemeldet. Die Cloud war nicht erreichbar.';
    } finally {
      _session = null;
      devices = [];
      history = [];
      historyTotal = 0;
      historyOffset = 0;
      historyDevice = '';
      historyLoaded = false;
      state = {};
      await mobile.invokeMethod<void>('secureDelete');
    }
  });
  void resume() {
    _foreground = true;
  }

  Future<void> suspend() async {
    _foreground = false;
    _timer?.cancel();
    if (printing) await cancelPrint();
    if (_session != null) {
      try {
        await call({'operation': 'disconnect'});
        state = {};
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await work();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    if (printing) unawaited(cancelPrint().catchError((_) {}));
    if (_session != null) {
      unawaited(
        call({
          'operation': 'disconnect',
        }).catchError((_) => <String, dynamic>{}),
      );
    }
    super.dispose();
  }
}
