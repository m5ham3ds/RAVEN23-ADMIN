import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _MemoryTokenStore implements AdminTokenStore {
  String? token = 'config-publisher-token';

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}

class _AppConfigAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.uri.path;
    final method = options.method;
    String body = '{"success":true,"data":{}}';

    if (method == 'POST' && path.endsWith('/admin/app-config/drafts')) {
      body = '{"success":true,"data":{"revision":{"id":42,"status":"draft","payload":{}}}}';
    } else if (method == 'PUT' && path.endsWith('/admin/app-config/drafts/42')) {
      body = '{"success":true,"data":{"revision":{"id":42,"status":"draft","payload":{}}}}';
    } else if (method == 'PUT' && path.endsWith('/admin/runtime-config')) {
      body = '{"success":true,"data":{"settings":{"maintenance_mode":true,"maintenance_message":"Paused"}}}';
    }

    return ResponseBody.fromString(
      body,
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _ConfigHarness {
  _ConfigHarness({
    required this.controller,
    required this.adapter,
    required this.dio,
  });

  final AdminAppController controller;
  final _AppConfigAdapter adapter;
  final Dio dio;

  static Future<_ConfigHarness> create(Set<String> permissions) async {
    final adapter = _AppConfigAdapter();
    final dio = Dio(
      BaseOptions(baseUrl: 'https://api.example.test/api/v1/'),
    )..httpClientAdapter = adapter;
    final client = AdminApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      tokenStore: _MemoryTokenStore(),
      dio: dio,
    );
    final controller = AdminAppController(
      backendConfigured: true,
      apiClient: client,
      authRepository: null,
    );
    await Future<void>.delayed(Duration.zero);
    controller.session = AdminSession(
      id: 'publisher-11',
      displayName: 'Configuration Publisher',
      email: 'publisher@example.test',
      role: 'administrator',
      permissions: permissions,
    );
    return _ConfigHarness(
      controller: controller,
      adapter: adapter,
      dio: dio,
    );
  }

  void dispose() {
    controller.dispose();
    dio.close(force: true);
  }
}

Map<String, dynamic> _body(RequestOptions request) {
  final raw = request.data;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is String) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  }
  return <String, dynamic>{};
}

void _expectAdminRequest(
  RequestOptions request, {
  required String method,
  required String path,
}) {
  expect(request.method, method);
  expect(request.uri.path, '/api/v1/$path');
  expect(
    request.headers['Authorization'],
    'Bearer config-publisher-token',
  );
}

void main() {
  group('ADMIN app configuration permissions and API contracts', () {
    const payload = <String, dynamic>{
      'features': {'enable_stream': false},
      'branding': {'app_logo_url': ''},
    };

    test('config.write cannot create or publish an app configuration revision', () async {
      final harness = await _ConfigHarness.create({'config.write'});
      addTearDown(harness.dispose);

      await expectLater(
        harness.controller.createAppConfigDraft(payload),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        harness.controller.publishAppConfigDraft(42),
        throwsA(isA<AdminApiException>()),
      );

      final settings = await harness.controller.updateRuntimeSettings(
        maintenanceMode: true,
        message: '  Maintenance  ',
      );
      expect(settings['maintenance_mode'], isTrue);
      expect(harness.adapter.requests, hasLength(1));
      _expectAdminRequest(
        harness.adapter.requests.single,
        method: 'PUT',
        path: 'admin/runtime-config',
      );
      expect(_body(harness.adapter.requests.single), {
        'maintenance_mode': true,
        'maintenance_message': 'Maintenance',
      });
    });

    test('config.publish creates, updates, publishes and restores revisions', () async {
      final harness = await _ConfigHarness.create({'config.publish'});
      addTearDown(harness.dispose);

      final created = await harness.controller.createAppConfigDraft(payload);
      expect(created['id'], 42);
      await harness.controller.updateAppConfigDraft(
        revisionId: 42,
        payload: payload,
      );
      await harness.controller.publishAppConfigDraft(42);
      await harness.controller.restoreAppConfigRevision(12);

      final requests = harness.adapter.requests;
      expect(requests, hasLength(4));
      final expected = [
        ('POST', 'admin/app-config/drafts'),
        ('PUT', 'admin/app-config/drafts/42'),
        ('POST', 'admin/app-config/drafts/42/publish'),
        ('POST', 'admin/app-config/12/restore'),
      ];
      for (var i = 0; i < expected.length; i++) {
        _expectAdminRequest(
          requests[i],
          method: expected[i].$1,
          path: expected[i].$2,
        );
      }
      expect(_body(requests.first), {
        'schema_version': 1,
        'payload': payload,
      });
      expect(_body(requests[1]), {'payload': payload});
    });

    test('config.read can inspect the app-config resource but cannot mutate it', () async {
      final harness = await _ConfigHarness.create({'config.read'});
      addTearDown(harness.dispose);

      await harness.controller.loadResource(
        'admin/app-config',
        permission: 'config.read',
      );
      expect(harness.adapter.requests, hasLength(1));
      _expectAdminRequest(
        harness.adapter.requests.single,
        method: 'GET',
        path: 'admin/app-config',
      );

      await expectLater(
        harness.controller.createAppConfigDraft(payload),
        throwsA(isA<AdminApiException>()),
      );
      expect(harness.adapter.requests, hasLength(1));
    });

    test('config.publish is a delegatable administrator permission', () async {
      final harness = await _ConfigHarness.create({'admins.update_permissions'});
      addTearDown(harness.dispose);

      await harness.controller.updateAdministratorPermissions(
        membershipId: 'membership-22',
        permissions: ['dashboard.read', 'config.publish'],
      );

      final request = harness.adapter.requests.single;
      _expectAdminRequest(
        request,
        method: 'PATCH',
        path: 'admin/administrators/membership-22/permissions',
      );
      expect(_body(request)['permissions'], contains('config.publish'));
    });
  });
}
