import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:plate_studio/features/device/cloud_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'official ticket and token login shapes are parsed without URL callbacks',
    () {
      expect(
        CloudController.parseLogin(
          '{"command":"user_ticket_login","data":{"ticket":"abc123"}}',
        ),
        {'ticket': 'abc123'},
      );
      expect(
        CloudController.parseLogin(
          '{"command":"user_login","data":{"token":"a","refresh_token":"r","expires_in":"3600"}}',
        )['expiresIn'],
        3600,
      );
      expect(
        () => CloudController.parseLogin(
          '{"command":"unknown","data":{"token":"a"}}',
        ),
        throwsFormatException,
      );
      expect(
        () => CloudController.parseLogin(
          '{"command":"user_login","data":{"url":"http://attacker"}}',
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'restores from keychain and clears local session when remote logout fails',
    () async {
      String? saved = jsonEncode({
        'accessToken': 'fixture-token',
        'refreshToken': 'fixture-refresh',
        'profile': {'uid': 'test', 'name': 'Test'},
        'region': 'GLOBAL',
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, (call) async {
            if (call.method == 'secureRead') return saved;
            if (call.method == 'secureDelete') {
              saved = null;
              return null;
            }
            throw PlatformException(code: 'unexpected');
          });
      final cloud = CloudController(
        request: (request) async {
          if (request['operation'] == 'logout') throw StateError('offline');
          return {};
        },
      );
      await cloud.restore();
      expect(cloud.loggedIn, true);
      expect(cloud.name, 'Test');
      await cloud.logout();
      expect(cloud.loggedIn, false);
      expect(saved, isNull);
      expect(cloud.error, contains('Signed out locally'));
      cloud.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, null);
    },
  );
  test(
    'official ticket callback requires the random local route and saves only the verified session',
    () async {
      final answer = Completer<String?>();
      final requests = <Map<String, Object?>>[];
      String? saved;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, (call) async {
            switch (call.method) {
              case 'cloudLogin':
                final base = (call.arguments as Map)['callbackBase'];
                final client = HttpClient();
                try {
                  var request = await client.getUrl(
                    Uri.parse('$base-wrong/api/user/login?ticket=fixture'),
                  );
                  var response = await request.close();
                  expect(response.statusCode, 400);
                  await response.drain<void>();
                  request = await client.getUrl(
                    Uri.parse('$base/api/user/login?ticket=fixture'),
                  );
                  response = await request.close();
                  expect(response.statusCode, 200);
                  await response.drain<void>();
                } finally {
                  client.close(force: true);
                }
                return answer.future;
              case 'cloudFinish':
                if (call.arguments is String && !answer.isCompleted) {
                  answer.complete(call.arguments as String);
                }
                return null;
              case 'secureWrite':
                saved = call.arguments as String;
                return null;
              default:
                throw PlatformException(code: 'unexpected');
            }
          });
      final cloud = CloudController(
        request: (r) async {
          requests.add(r);
          switch (r['operation']) {
            case 'ticket':
              return {
                'accessToken': 'fixture-access',
                'refreshToken': 'fixture-refresh',
                'expiresIn': 3600,
              };
            case 'profile':
              return {'uid': 'fixture-user', 'name': 'Test'};
            case 'devices':
              throw StateError('offline test');
            default:
              return {};
          }
        },
      );
      await HttpOverrides.runWithHttpOverrides(cloud.login, _LoopbackHttp());
      expect(cloud.loggedIn, true);
      expect(requests[0]['ticket'], 'fixture');
      expect(requests[1]['accessToken'], 'fixture-access');
      expect(jsonDecode(saved!)['profile']['uid'], 'fixture-user');
      cloud.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, null);
    },
  );
  test(
    'refresh preserves the previous refresh token when the service omits rotation',
    () async {
      String? saved = jsonEncode({
        'accessToken': 'expired',
        'refreshToken': 'keep-refresh',
        'expiresAt': 0,
        'profile': {'uid': 'test', 'name': 'Test'},
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, (call) async {
            if (call.method == 'secureRead') return saved;
            if (call.method == 'secureWrite') {
              saved = call.arguments as String;
              return null;
            }
            throw PlatformException(code: 'unexpected');
          });
      final cloud = CloudController(
        request: (r) async {
          if (r['operation'] == 'refresh') {
            return {
              'accessToken': 'new-access',
              'refreshToken': '',
              'expiresIn': 3600,
            };
          }
          if (r['operation'] == 'devices') throw StateError('offline fixture');
          return {};
        },
      );
      await cloud.restore();
      await cloud.refreshDevices();
      expect(jsonDecode(saved!)['accessToken'], 'new-access');
      expect(jsonDecode(saved!)['refreshToken'], 'keep-refresh');
      cloud.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(CloudController.mobile, null);
    },
  );
}

// Only the explicit 127.0.0.1 callback fixture uses real sockets.
class _LoopbackHttp extends HttpOverrides {}
