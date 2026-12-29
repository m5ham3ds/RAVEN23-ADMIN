import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _MemoryAdminTokenStore implements AdminTokenStore {
  @override
  Future<String?> read() async => 'app-config-widget-test-token';

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}
}

class _AdminConfigWidgetAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  bool includeDraft = false;

  static const _activePayload = <String, dynamic>{
    'features': {'enable_stream': true, 'enable_download': true},
  };

  Map<String, dynamic> _configuration() => {
        'active': {
          'id': 7,
          'status': 'published',
          'payload': _activePayload,
        },
        'drafts': includeDraft
            ? [
                {
                  'id': 42,
                  'status': 'draft',
                  'created_at': '2026-12-29T12:00:00Z',
                  'payload': _activePayload,
                },
              ]
            : <dynamic>[],
        'history': [
          {
            'id': 7,
            'status': 'published',
            'published_at': '2026-12-29T10:00:00Z',
            'payload': _activePayload,
          },
        ],
      };

  dynamic _responseFor(RequestOptions options) {
    final path = options.uri.path;
    final method = options.method.toUpperCase();

    if (method == 'GET' && path.endsWith('/admin/overview')) {
      return {
        'success': true,
        'data': {
          'metrics': {
            'total_users': 1,
            'active_users': 1,
          },
        },
      };
    }

    if (method == 'GET' && path.endsWith('/admin/app-config')) {
      return {'success': true, 'data': _configuration()};
    }

    if (method == 'POST' && path.endsWith('/admin/app-config/drafts')) {
      includeDraft = true;
      return {
        'success': true,
        'data': {
          'revision': {
            'id': 42,
            'status': 'draft',
            'payload': _activePayload,
          },
        },
      };
    }

    if (method == 'PUT' && path.endsWith('/admin/app-config/drafts/42')) {
      return {
        'success': true,
        'data': {
          'revision': {
            'id': 42,
            'status': 'draft',
            'payload': _activePayload,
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
    requests.add(options);
    final response = _responseFor(options);
    return ResponseBody.fromString(
      jsonEncode(response),
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _AdminConfigWidgetHarness {
  _AdminConfigWidgetHarness({
    required this.controller,
    required this.adapter,
    required this.dio,
  });

  final AdminAppController controller;
  final _AdminConfigWidgetAdapter adapter;
  final Dio dio;

  static Future<_AdminConfigWidgetHarness> create({
    required Set<String> permissions,
    bool includeDraft = false,
  }) async {
    final adapter = _AdminConfigWidgetAdapter()..includeDraft = includeDraft;
    final dio = Dio(
      BaseOptions(baseUrl: 'https://admin-widget.test/api/v1/'),
    )..httpClientAdapter = adapter;
    final client = AdminApiClient(
      baseUri: Uri.parse('https://admin-widget.test/api/v1'),
      tokenStore: _MemoryAdminTokenStore(),
      dio: dio,
    );
    final controller = AdminAppController(
      backendConfigured: true,
      apiClient: client,
      authRepository: null,
      restoreSessionOnCreate: false,
    );
    controller.session = AdminSession(
      id: 'config-widget-admin',
      displayName: 'Configuration Test Admin',
      email: 'config-admin@example.test',
      role: 'administrator',
      permissions: permissions,
    );
    return _AdminConfigWidgetHarness(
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

Future<void> _pumpFrames(
  WidgetTester tester, {
  int frames = 12,
}) async {
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _mountAdminAtPhoneWidth(
  WidgetTester tester,
  _AdminConfigWidgetHarness harness,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
  await _pumpFrames(tester);
}

Future<void> _openAppConfiguration(WidgetTester tester) async {
  final more = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text('المزيد'),
  );
  expect(more, findsOneWidget);
  await tester.tap(more);
  await _pumpFrames(tester, frames: 4);

  final destination = find.text('إعدادات التطبيق');
  expect(destination, findsOneWidget);
  await tester.tap(destination);
  await _pumpFrames(tester, frames: 10);
}

Future<void> _scrollToAdminAction(WidgetTester tester, Finder target) async {
  final pageScrollable = find.descendant(
    of: find.byKey(const ValueKey('admin-resource-page-scroll')),
    matching: find.byType(Scrollable),
  ).first;
  await tester.scrollUntilVisible(
    target,
    320,
    scrollable: pageScrollable,
    maxScrolls: 12,
  );
  await tester.pump();
}

Map<String, dynamic> _requestBody(RequestOptions request) {
  final raw = request.data;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is String) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  }
  return <String, dynamic>{};
}

void main() {
  testWidgets(
    'config.read displays active revision and history without mutation controls',
    (tester) async {
      final harness = await _AdminConfigWidgetHarness.create(
        permissions: {'dashboard.read', 'config.read'},
      );
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _mountAdminAtPhoneWidth(tester, harness);
      await _openAppConfiguration(tester);

      expect(find.text('النسخة النشطة رقم 7'), findsOneWidget);
      expect(find.text('سجل النسخ المنشورة'), findsOneWidget);
      expect(find.text('نسخة رقم 7'), findsOneWidget);

      final editor = tester.widget<TextField>(find.byType(TextField).first);
      expect(editor.readOnly, isTrue);
      expect(find.text('حفظ المسودة'), findsNothing);
      expect(find.text('نشر النسخة'), findsNothing);
      expect(find.text('استرجاع'), findsNothing);

      final configReads = harness.adapter.requests.where(
        (request) =>
            request.method.toUpperCase() == 'GET' &&
            request.uri.path.endsWith('/admin/app-config'),
      );
      expect(configReads, hasLength(1));
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.uri.path.contains('/admin/app-config/drafts') ||
              request.uri.path.endsWith('/admin/app-config/7/restore'),
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'publisher creates a draft, confirms publication and restores a history revision',
    (tester) async {
      final harness = await _AdminConfigWidgetHarness.create(
        permissions: {'dashboard.read', 'config.read', 'config.publish'},
      );
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _mountAdminAtPhoneWidth(tester, harness);
      await _openAppConfiguration(tester);

      final editorFinder = find.byType(TextField).first;
      final editor = tester.widget<TextField>(editorFinder);
      const payload = '{"features":{"enable_stream":false,"enable_download":true}}';
      editor.controller!.value = TextEditingValue(
        text: payload,
        selection: TextSelection.collapsed(offset: payload.length),
      );
      editor.onChanged?.call(payload);
      await _pumpFrames(tester, frames: 3);

      final saveDraft = find.text('حفظ المسودة');
      await _scrollToAdminAction(tester, saveDraft);
      await tester.tap(saveDraft);
      await _pumpFrames(tester, frames: 10);

      final createRequest = harness.adapter.requests.singleWhere(
        (request) =>
            request.method.toUpperCase() == 'POST' &&
            request.uri.path.endsWith('/admin/app-config/drafts'),
      );
      final createBody = _requestBody(createRequest);
      expect(createBody['schema_version'], 1);
      expect(
        (createBody['payload'] as Map)['features']['enable_stream'],
        isFalse,
      );

      final publish = find.text('نشر النسخة');
      await _scrollToAdminAction(tester, publish);
      expect(publish, findsOneWidget);
      await tester.tap(publish);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('نشر إعدادات التطبيق؟'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('نشر'),
        ),
      );
      await _pumpFrames(tester, frames: 10);

      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method.toUpperCase() == 'POST' &&
              request.uri.path.endsWith('/admin/app-config/drafts/42/publish'),
        ),
        isTrue,
      );

      final restore = find.text('استرجاع');
      await _scrollToAdminAction(tester, restore);
      await tester.tap(restore);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('استرجاع نسخة منشورة؟'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('استرجاع'),
        ),
      );
      await _pumpFrames(tester, frames: 10);

      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method.toUpperCase() == 'POST' &&
              request.uri.path.endsWith('/admin/app-config/7/restore'),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invalid JSON is rejected locally before an app-config mutation request',
    (tester) async {
      final harness = await _AdminConfigWidgetHarness.create(
        permissions: {'dashboard.read', 'config.read', 'config.publish'},
      );
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _mountAdminAtPhoneWidth(tester, harness);
      await _openAppConfiguration(tester);

      final editor = tester.widget<TextField>(find.byType(TextField).first);
      const invalidPayload = '[not-an-object]';
      editor.controller!.value = TextEditingValue(
        text: invalidPayload,
        selection: TextSelection.collapsed(offset: invalidPayload.length),
      );
      editor.onChanged?.call(invalidPayload);
      await _pumpFrames(tester, frames: 2);

      final saveDraft = find.text('حفظ المسودة');
      await _scrollToAdminAction(tester, saveDraft);
      await tester.tap(saveDraft);
      await _pumpFrames(tester, frames: 4);

      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method.toUpperCase() == 'POST' ||
              request.method.toUpperCase() == 'PUT',
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
