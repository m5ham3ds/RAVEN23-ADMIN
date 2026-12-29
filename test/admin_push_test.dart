import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _PushTokenStore implements AdminTokenStore {
  @override
  Future<String?> read() async => 'admin-push-test-token';

  @override
  Future<void> write(String token) async {}

  @override
  Future<void> clear() async {}
}

class _PushAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.uri.path;
    final method = options.method.toUpperCase();
    final response = method == 'GET' && path.endsWith('/admin/notifications')
        ? {
            'success': true,
            'data': {
              'summary': {
                'pending': 0,
                'processing': 0,
                'sent': 0,
                'failed': 0,
                'fcm_subscriptions': 3,
                'onesignal_subscriptions': 0,
              },
              'push_delivery_enabled': true,
              'push_delivery_ready': true,
              'push_provider': 'fcm',
              'items': <dynamic>[],
              'announcements': <dynamic>[],
            },
          }
        : method == 'POST' && path.endsWith('/admin/notifications/push')
            ? {
                'success': true,
                'data': {
                  'campaign_id': 'campaign-33',
                  'queued_accounts': 1,
                  'queued_devices': 2,
                  'status': 'queued',
                  'message': 'The push campaign was queued for delivery.',
                },
              }
            : {
                'success': true,
                'data': {
                  'metrics': {
                    'total_users': 12,
                    'active_users': 10,
                  },
                },
              };
    return ResponseBody.fromString(
      jsonEncode(response),
      method == 'POST' ? 202 : 200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _PushHarness {
  _PushHarness(this.controller, this.adapter, this.dio);

  final AdminAppController controller;
  final _PushAdapter adapter;
  final Dio dio;

  static Future<_PushHarness> create() async {
    final adapter = _PushAdapter();
    final dio = Dio(
      BaseOptions(baseUrl: 'https://api.example.test/api/v1/'),
    )..httpClientAdapter = adapter;
    final client = AdminApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      tokenStore: _PushTokenStore(),
      dio: dio,
    );
    final controller = AdminAppController(
      backendConfigured: true,
      apiClient: client,
      authRepository: null,
      restoreSessionOnCreate: false,
    );
    controller.session = const AdminSession(
      id: 'push-admin',
      displayName: 'Push Test Admin',
      email: 'push-admin@example.test',
      role: 'administrator',
      permissions: {
        'dashboard.read',
        'notifications.read',
        'notifications.publish',
        'notifications.push',
      },
    );
    return _PushHarness(controller, adapter, dio);
  }

  void dispose() {
    controller.dispose();
    dio.close(force: true);
  }
}

Future<void> _pumpFrames(WidgetTester tester, [int count = 10]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _scrollToNotificationWidget(
  WidgetTester tester,
  Finder target,
) async {
  final pageScrollable = find.descendant(
    of: find.byKey(const ValueKey('admin-resource-page-scroll')),
    matching: find.byType(Scrollable),
  ).first;
  await tester.scrollUntilVisible(
    target,
    260,
    scrollable: pageScrollable,
    maxScrolls: 12,
  );
  await tester.pump();
}

Finder _field(String label) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == label,
      skipOffstage: false,
      description: 'TextField labeled "$label"',
    );

void main() {
  test('Push campaign API requires the dedicated permission before network access',
      () async {
    final harness = await _PushHarness.create();
    addTearDown(harness.dispose);
    harness.controller.session = const AdminSession(
      id: 'inbox-only-admin',
      displayName: 'Inbox Only',
      email: 'inbox@example.test',
      role: 'administrator',
      permissions: {'notifications.publish'},
    );

    await expectLater(
      harness.controller.sendPushNotification(
        title: 'Service notice',
        body: 'A new release is ready.',
        audience: 'all',
      ),
      throwsA(isA<AdminApiException>()),
    );
    expect(harness.adapter.requests, isEmpty);
  });

  testWidgets(
    'ADMIN can queue a targeted FCM notification from the Notifications page',
    (tester) async {
      final harness = await _PushHarness.create();
      expect(harness.controller.can('notifications.push'), isTrue);
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);

      await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
      await _pumpFrames(tester, 12);
      final notifications = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('الإشعارات'),
      );
      expect(notifications, findsOneWidget);
      await tester.tap(notifications);
      await _pumpFrames(tester, 16);

      final pushTitleFinder =
          find.text('إشعار فوري عبر FCM', skipOffstage: false);
      await _scrollToNotificationWidget(tester, pushTitleFinder);
      await _pumpFrames(tester, 2);
      expect(find.text('إشعار فوري عبر FCM'), findsOneWidget);
      final subscriptionCount =
          find.textContaining('اشتراكات FCM المسجلة: 3', skipOffstage: false);
      await _scrollToNotificationWidget(tester, subscriptionCount);
      expect(subscriptionCount, findsOneWidget);

      final audience = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'الجمهور المستهدف',
        skipOffstage: false,
      );
      await _scrollToNotificationWidget(tester, audience);
      expect(audience, findsOneWidget);
      await tester.tap(audience);
      await _pumpFrames(tester, 2);
      await tester.tap(find.text('حساب محدد بالبريد').last);
      await _pumpFrames(tester, 3);

      final targetEmail = _field('بريد حساب RAVEN23 المستهدف');
      await _scrollToNotificationWidget(tester, targetEmail);
      await tester.enterText(targetEmail, 'target@example.test');
      final pushTitle = _field('عنوان إشعار Push');
      await _scrollToNotificationWidget(tester, pushTitle);
      await tester.enterText(pushTitle, 'Important account notice');
      final pushBody = _field('نص إشعار Push');
      await _scrollToNotificationWidget(tester, pushBody);
      await tester.enterText(pushBody, 'Please review your account settings.');
      final sendLabel = find.text('إرسال إشعار Push', skipOffstage: false);
      final sendButton = find.ancestor(
        of: sendLabel,
        matching: find.byType(FilledButton),
      ).first;
      await _scrollToNotificationWidget(tester, sendButton);
      await tester.ensureVisible(sendButton);
      await _pumpFrames(tester, 2);
      await tester.tap(sendButton);
      await _pumpFrames(tester, 12);

      final pushRequests = harness.adapter.requests
          .where(
            (item) =>
                item.method == 'POST' &&
                item.uri.path.endsWith('/admin/notifications/push'),
          )
          .toList();
      expect(pushRequests, hasLength(1));
      final request = pushRequests.single;
      final raw = request.data;
      final payload = raw is Map
          ? Map<String, dynamic>.from(raw)
          : Map<String, dynamic>.from(jsonDecode(raw as String) as Map);
      expect(payload, {
        'title': 'Important account notice',
        'body': 'Please review your account settings.',
        'audience': 'user',
        'target_email': 'target@example.test',
      });
      expect(find.textContaining('أُدرج الإشعار في طابور التسليم'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
