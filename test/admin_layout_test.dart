import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _MemoryTokenStore implements AdminTokenStore {
  @override
  Future<String?> read() async => 'layout-test-token';

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}
}

class _OverviewAdapter implements HttpClientAdapter {
  static final _body = jsonEncode({
    'success': true,
    'data': {
      'metrics': {
        'total_users': 148,
        'active_users': 121,
        'verified_users': 96,
        'active_sessions': 24,
      },
    },
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      _body,
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _LayoutHarness {
  _LayoutHarness(this.controller, this.dio);

  final AdminAppController controller;
  final Dio dio;

  static Future<_LayoutHarness> create() async {
    final dio = Dio(
      BaseOptions(baseUrl: 'https://api.example.test/api/v1/'),
    )..httpClientAdapter = _OverviewAdapter();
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

    // Complete the controller's fail-closed startup before installing the
    // isolated test principal. No production identity or storage is used.
    await controller.restoreSession();
    controller.isRestoring = false;
    controller.session = const AdminSession(
      id: 'layout-owner',
      displayName: 'Layout Test Owner',
      email: 'layout-owner@example.test',
      role: 'owner',
      permissions: {},
    );

    return _LayoutHarness(controller, dio);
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

void main() {
  testWidgets(
    'ADMIN spacing theme preserves card, input and list-tile breathing room',
    (tester) async {
      final harness = await _LayoutHarness.create();
      addTearDown(harness.dispose);
      await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
      await _pumpFrames(tester);

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      final theme = app.theme!;
      expect(
        theme.cardTheme.margin,
        const EdgeInsets.symmetric(vertical: 6),
      );
      expect(
        theme.inputDecorationTheme.contentPadding,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      );
      expect(theme.listTileTheme.minVerticalPadding, 8);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'dashboard and settings remain overflow-free across mobile and desktop widths',
    (tester) async {
      final harness = await _LayoutHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      tester.view.devicePixelRatio = 1;
      for (final width in [320.0, 360.0, 412.0, 899.0, 900.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
        await _pumpFrames(tester);

        expect(find.text('مؤشرات النظام'), findsOneWidget,
            reason: 'Dashboard did not render at width $width.');
        expect(
          tester.takeException(),
          isNull,
          reason: 'Dashboard overflowed at width $width.',
        );
      }

      // Verify that the same settings surface also fits on a narrow phone
      // and at the desktop sidebar breakpoint.
      tester.view.physicalSize = const Size(320, 800);
      await tester.pump();
      await tester.tap(find.byTooltip('الإعدادات'));
      await _pumpFrames(tester, frames: 8);
      expect(find.text('إدارة تفضيلات التطبيق والجلسة الإدارية.'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Settings overflowed at 320 logical pixels.',
      );

      for (final width in [360.0, 900.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pump();
        await _pumpFrames(tester, frames: 8);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Settings overflowed at width $width.',
        );
      }

      harness.controller.toggleLocale();
      await _pumpFrames(tester, frames: 8);
      expect(
        find.text('Manage app preferences and your administrator session.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
