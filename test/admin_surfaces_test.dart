import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _MemoryTokenStore implements AdminTokenStore {
  @override
  Future<String?> read() async => 'surface-test-token';

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}
}

class _RecordedRequest {
  const _RecordedRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.data,
  });

  final String method;
  final String path;
  final Map<String, dynamic> query;
  final dynamic data;
}

class _AdminSurfaceAdapter implements HttpClientAdapter {
  final List<_RecordedRequest> requests = [];
  final List<Map<String, dynamic>> announcements = [];
  final List<Map<String, dynamic>> releases = [];
  final List<Map<String, dynamic>> administrators = [];

  static const _userRecord = <String, dynamic>{
    'id': 7,
    'name': 'Sample User',
    'email': 'sample.user@example.test',
    'status': 'active',
    'account_status': 'active',
    'provider': 'password',
    'devices_count': 1,
    'push_subscriptions_count': 0,
    'is_admin': false,
    'is_verified': true,
    'is_guest': false,
    'joined_at': '2026-12-01T10:00:00Z',
  };

  String _apiPath(Uri uri) {
    const marker = '/api/v1/';
    final path = uri.path;
    final index = path.indexOf(marker);
    return index < 0
        ? path.replaceFirst(RegExp(r'^/+'), '')
        : path.substring(index + marker.length);
  }

  dynamic _decodeData(dynamic value) {
    if (value is String && value.isNotEmpty) {
      try {
        return jsonDecode(value);
      } catch (_) {
        return value;
      }
    }
    return value;
  }

  Map<String, dynamic>? _findById(
    List<Map<String, dynamic>> records,
    String id,
  ) {
    for (final record in records) {
      if (record['id']?.toString() == id) return record;
    }
    return null;
  }

  dynamic _responseFor(String method, String path) {
    if (method == 'GET' && path == 'admin/overview') {
      return {
        'success': true,
        'data': {
          'metrics': {
            'total_users': 148,
            'active_users': 121,
            'verified_users': 96,
            'active_sessions': 24,
          },
        },
      };
    }

    if (method == 'GET' && path == 'admin/users') {
      return {
        'success': true,
        'data': {
          'items': [_userRecord],
          'pagination': {'page': 1, 'last_page': 1, 'total': 1},
        },
      };
    }

    if (method == 'GET' && path == 'admin/users/7') {
      return {
        'success': true,
        'data': {
          ..._userRecord,
          'wallet': {'balance_cents': 0, 'currency': 'USD'},
          'entitlements': <dynamic>[],
        },
      };
    }

    if (method == 'GET' && path == 'admin/notifications') {
      return {
        'success': true,
        'data': {
          'items': <dynamic>[],
          'announcements': announcements,
        },
      };
    }

    if (method == 'PATCH' &&
        path.startsWith('admin/notifications/announcements/')) {
      final id = path.substring('admin/notifications/announcements/'.length);
      final item = _findById(announcements, id);
      if (item != null && requests.last.data is Map) {
        item.addAll(Map<String, dynamic>.from(requests.last.data as Map));
      }
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'DELETE' &&
        path.startsWith('admin/notifications/announcements/')) {
      final id = path.substring('admin/notifications/announcements/'.length);
      announcements.removeWhere((item) => item['id']?.toString() == id);
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'GET' && path == 'admin/releases') {
      return {
        'success': true,
        'data': {'items': releases},
      };
    }

    if (method == 'PUT' &&
        path.startsWith('admin/releases/') &&
        !path.endsWith('/publish') &&
        !path.endsWith('/block') &&
        !path.endsWith('/restore')) {
      final id = path.substring('admin/releases/'.length);
      final item = _findById(releases, id);
      if (item != null && requests.last.data is Map) {
        item.addAll(Map<String, dynamic>.from(requests.last.data as Map));
      }
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'POST' &&
        (path.endsWith('/publish') ||
            path.endsWith('/block') ||
            path.endsWith('/restore'))) {
      final segments = path.split('/');
      final action = segments.last;
      final id = segments[segments.length - 2];
      final item = _findById(releases, id);
      if (item != null) {
        item['status'] = switch (action) {
          'publish' => 'published',
          'block' => 'blocked',
          _ => 'published',
        };
      }
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'GET' && path == 'admin/administrators') {
      return {
        'success': true,
        'data': {'items': administrators},
      };
    }

    if (method == 'PATCH' &&
        path.startsWith('admin/administrators/') &&
        path.endsWith('/permissions')) {
      final segments = path.split('/');
      final id = segments[segments.length - 2];
      final item = _findById(administrators, id);
      if (item != null && requests.last.data is Map) {
        item['permissions'] =
            (requests.last.data as Map)['permissions'] ?? <String>[];
      }
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'DELETE' && path.startsWith('admin/administrators/')) {
      final id = path.substring('admin/administrators/'.length);
      administrators.removeWhere((item) => item['id']?.toString() == id);
      return {'success': true, 'data': <String, dynamic>{}};
    }

    if (method == 'GET' && path == 'admin/runtime-config') {
      return {
        'success': true,
        'data': {
          'items': <dynamic>[],
          'settings': {
            'maintenance_mode': false,
            'maintenance_message': 'Scheduled maintenance',
          },
        },
      };
    }

    if (method == 'PUT' && path == 'admin/runtime-config') {
      final data = requests.last.data;
      return {
        'success': true,
        'data': {
          'settings': {
            'maintenance_mode': data is Map ? data['maintenance_mode'] : false,
            'maintenance_message': data is Map ? data['maintenance_message'] : '',
          },
        },
      };
    }

    return {'success': true, 'data': <String, dynamic>{}};
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = _apiPath(options.uri);
    requests.add(
      _RecordedRequest(
        method: options.method.toUpperCase(),
        path: path,
        query: Map<String, dynamic>.from(options.queryParameters),
        data: _decodeData(options.data),
      ),
    );
    final response = _responseFor(options.method.toUpperCase(), path);
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _SurfaceHarness {
  _SurfaceHarness(this.controller, this.adapter, this.dio);

  final AdminAppController controller;
  final _AdminSurfaceAdapter adapter;
  final Dio dio;

  static Future<_SurfaceHarness> create() async {
    final adapter = _AdminSurfaceAdapter();
    final dio = Dio(
      BaseOptions(baseUrl: 'https://admin.test/api/v1/'),
    )..httpClientAdapter = adapter;
    final client = AdminApiClient(
      baseUri: Uri.parse('https://admin.test/api/v1'),
      tokenStore: _MemoryTokenStore(),
      dio: dio,
    );
    final controller = AdminAppController(
      backendConfigured: true,
      apiClient: client,
      authRepository: null,
    );

    await controller.restoreSession();
    controller.isRestoring = false;
    controller.session = const AdminSession(
      id: 'surface-owner',
      displayName: 'Surface Test Owner',
      email: 'surface-owner@example.test',
      role: 'owner',
      permissions: {},
    );
    return _SurfaceHarness(controller, adapter, dio);
  }

  void dispose() {
    controller.dispose();
    dio.close(force: true);
  }
}

Future<void> _pumpFrames(
  WidgetTester tester, {
  int frames = 12,
}) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _textFieldWithLabel(String label) => find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == label,
      description: 'TextField with label "$label"',
    );

Finder _textFieldWithHint(String hint) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == hint,
      description: 'TextField with hint "$hint"',
    );

Future<void> _mountAtPhoneWidth(
  WidgetTester tester,
  _SurfaceHarness harness, {
  double width = 320,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 800);
  await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
  await _pumpFrames(tester);
}

Future<void> _selectBottomDestination(
  WidgetTester tester,
  String label,
) async {
  final destination = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );
  expect(destination, findsOneWidget, reason: 'Missing mobile destination: $label');
  await tester.tap(destination);
  await _pumpFrames(tester);
}

void main() {
  testWidgets(
    'Users search and record details render without compact-phone overflow',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await _selectBottomDestination(tester, 'المستخدمون');
      expect(find.text('ابحث بالاسم أو البريد أو اسم المستخدم'), findsOneWidget);
      expect(find.textContaining('Sample User'), findsOneWidget);

      final search = _textFieldWithHint('ابحث بالاسم أو البريد أو اسم المستخدم');
      expect(search, findsOneWidget);
      await tester.enterText(search, 'sample');
      await tester.tap(find.byTooltip('بحث'));
      await _pumpFrames(tester);

      final searchRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'GET' && request.path == 'admin/users',
      );
      expect(searchRequest.query['q'], 'sample');

      tester.testTextInput.hide();
      await _pumpFrames(tester, frames: 6);
      await tester.tap(find.textContaining('Sample User'));
      await _pumpFrames(tester);
      final detailRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'GET' && request.path == 'admin/users/7',
      );
      expect(detailRequest.path, 'admin/users/7');
      final actionHeading = find.text('إجراءات إدارة الحساب');
      final detailList = find.byType(ListView).last;
      await tester.drag(detailList, const Offset(0, -420));
      await _pumpFrames(tester, frames: 8);
      expect(actionHeading, findsOneWidget);
      expect(find.text('تعليق الحساب'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Notification composer submits a valid in-app announcement',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await _selectBottomDestination(tester, 'الإشعارات');
      expect(find.text('نشر إعلان داخل التطبيق'), findsOneWidget);

      final title = _textFieldWithLabel('عنوان الإعلان');
      final body = _textFieldWithLabel('محتوى الإعلان');
      expect(title, findsOneWidget);
      expect(body, findsOneWidget);
      await tester.enterText(title, 'Maintenance notice');
      await tester.enterText(body, 'The service will be updated tonight.');

      final publish = find.text('نشر الإعلان');
      await tester.ensureVisible(publish);
      await tester.tap(publish);
      await _pumpFrames(tester);

      final request = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'POST' &&
            request.path == 'admin/notifications/announcements',
      );
      expect(request.data, isA<Map>());
      expect(request.data['title'], 'Maintenance notice');
      expect(request.data['body'], 'The service will be updated tonight.');
      expect(request.data['category'], 'info');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Release composer validates and submits an HTTPS Android draft',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await _selectBottomDestination(tester, 'الإصدارات');
      expect(find.text('إضافة إصدار Android'), findsOneWidget);

      await tester.enterText(_textFieldWithLabel('رقم الإصدار'), '2.4.0');
      await tester.enterText(_textFieldWithLabel('رقم البناء'), '240');
      await tester.enterText(
        _textFieldWithLabel('رابط APK آمن HTTPS'),
        'https://downloads.example.test/raven23-2.4.0.apk',
      );
      await tester.enterText(
        _textFieldWithLabel('ملاحظات الإصدار'),
        'Responsive ADMIN improvements.',
      );
      tester.testTextInput.hide();
      await _pumpFrames(tester, frames: 6);

      final save = find.text('حفظ كمسودة');
      await tester.ensureVisible(save);
      await _pumpFrames(tester, frames: 4);
      await tester.tap(save);
      await _pumpFrames(tester);

      final request = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'POST' && request.path == 'admin/releases',
      );
      expect(request.data['version'], '2.4.0');
      expect(request.data['build_number'], 240);
      expect(
        request.data['download_url'],
        'https://downloads.example.test/raven23-2.4.0.apk',
      );
      expect(request.data['platform'], 'android');
      expect(request.data['channel'], 'stable');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Runtime settings drawer editor persists maintenance mode and message',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 8);
      expect(find.text('إعدادات النظام'), findsOneWidget);
      await tester.tap(find.text('إعدادات النظام'));
      await _pumpFrames(tester);

      expect(find.text('التحكم الفعلي في النظام'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.enterText(
        _textFieldWithLabel('رسالة الصيانة'),
        'Emergency maintenance window',
      );

      final save = find.text('حفظ إعدادات النظام');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await _pumpFrames(tester);

      final request = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'PUT' && request.path == 'admin/runtime-config',
      );
      expect(request.data['maintenance_mode'], isTrue);
      expect(request.data['maintenance_message'], 'Emergency maintenance window');
      expect(tester.takeException(), isNull);
    },
  );
}
