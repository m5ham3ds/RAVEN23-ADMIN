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
  final List<Map<String, dynamic>> responses = [];
  final List<Map<String, dynamic>> announcements = [];
  final List<Map<String, dynamic>> releases = [];
  final List<Map<String, dynamic>> administrators = [];
  final List<Map<String, dynamic>> devices = [];
  final List<Map<String, dynamic>> supportTickets = [
    <String, dynamic>{
      'id': '7c17e4c0-5c14-4a6f-9aa5-9a96c8f50001',
      'reference': 'RV-8C8F5001',
      'category': 'playback',
      'subject': 'Playback keeps buffering',
      'status': 'open',
      'customer': <String, dynamic>{
        'name': 'Sample User',
        'email': 'sample.user@example.test',
      },
      'messages': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'message-1',
          'sender_type': 'user',
          'sender_label': 'Sample User',
          'body': 'The video stops after playback starts.',
          'created_at': '2027-01-02T04:00:00Z',
        },
      ],
      'can_reply': true,
    },
  ];

  bool playbackDiagnosticsFails = false;
  Map<String, dynamic> playbackDiagnostics = <String, dynamic>{
    'generated_at': '2027-01-01T16:30:00Z',
    'period_days': 7,
    'minimum_cohort': 10,
    'suppressed': false,
    'summary': <String, dynamic>{
      'report_count': 50,
      'reporting_accounts': 12,
      'failed_start_count': 6,
      'playback_error_count': 4,
      'buffering_issue_count': 3,
      'slow_start_count': 2,
      'provider_issue_count': 1,
      'network_issue_count': 1,
      'subtitle_issue_count': 1,
      'decoding_issue_count': 0,
      'average_startup_ms': 2400,
      'average_buffering_ms': 1700,
      'average_watched_ms': 420000,
    },
    'by_provider': <Map<String, dynamic>>[
      <String, dynamic>{
        'provider_key': 'quickjs',
        'report_count': 20,
        'reporting_accounts': 11,
        'average_startup_ms': 1800,
        'average_buffering_ms': 900,
        'total_errors': 2,
      },
    ],
    'by_media_type': <Map<String, dynamic>>[
      <String, dynamic>{
        'media_type': 'tv',
        'report_count': 24,
        'reporting_accounts': 11,
        'average_startup_ms': 1900,
        'average_buffering_ms': 1000,
        'total_errors': 3,
      },
    ],
    'by_network_class': <Map<String, dynamic>>[
      <String, dynamic>{
        'network_class': 'wifi',
        'report_count': 35,
        'reporting_accounts': 12,
        'average_startup_ms': 2100,
        'average_buffering_ms': 1100,
        'total_errors': 4,
      },
    ],
    'by_failure_category': <Map<String, dynamic>>[
      <String, dynamic>{
        'failure_category': 'buffering',
        'report_count': 12,
        'reporting_accounts': 10,
        'average_startup_ms': 2000,
        'average_buffering_ms': 2600,
        'total_errors': 8,
      },
    ],
    'by_version': <Map<String, dynamic>>[
      <String, dynamic>{
        'app_version': '2.4.0',
        'app_build': '240',
        'platform': 'android',
        'report_count': 18,
        'reporting_accounts': 11,
        'average_startup_ms': 1900,
        'average_buffering_ms': 800,
        'total_errors': 2,
      },
    ],
    'by_surface': <Map<String, dynamic>>[
      <String, dynamic>{
        'surface': 'mobile',
        'report_count': 30,
        'reporting_accounts': 12,
        'average_startup_ms': 2200,
        'average_buffering_ms': 1300,
        'total_errors': 4,
      },
    ],
    'by_platform': <Map<String, dynamic>>[
      <String, dynamic>{
        'platform': 'android',
        'report_count': 28,
        'reporting_accounts': 11,
        'average_startup_ms': 2100,
        'average_buffering_ms': 1200,
        'total_errors': 3,
      },
    ],
  };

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
    if (method == 'GET' && path == 'admin/support/tickets') {
      final items = supportTickets.map((ticket) {
        final item = Map<String, dynamic>.from(ticket)..remove('messages');
        return item;
      }).toList(growable: false);
      return {
        'success': true,
        'data': {
          'items': items,
          'pagination': {
            'current_page': 1,
            'last_page': 1,
            'per_page': 25,
            'total': items.length,
          },
        },
      };
    }
    if (method == 'GET' && path.startsWith('admin/support/tickets/')) {
      final id = path.substring('admin/support/tickets/'.length);
      final ticket = supportTickets.where((item) => item['id'] == id).firstOrNull;
      if (ticket != null) return {'success': true, 'data': ticket};
    }
    if (method == 'POST' && path.startsWith('admin/support/tickets/') && path.endsWith('/messages')) {
      final segments = path.split('/');
      final id = segments[segments.length - 2];
      final ticket = supportTickets.where((item) => item['id'] == id).firstOrNull;
      if (ticket != null) {
        final body = requests.last.data is Map ? (requests.last.data as Map)['message']?.toString() ?? '' : '';
        (ticket['messages'] as List<Map<String, dynamic>>).add({
          'id': 'message-${(ticket['messages'] as List).length + 1}',
          'sender_type': 'admin',
          'sender_label': 'RAVEN23 Support',
          'body': body,
          'created_at': '2027-01-02T04:01:00Z',
        });
        ticket['status'] = 'waiting_user';
        return {'success': true, 'data': ticket};
      }
    }
    if (method == 'PATCH' && path.startsWith('admin/support/tickets/') && path.endsWith('/status')) {
      final segments = path.split('/');
      final id = segments[segments.length - 2];
      final ticket = supportTickets.where((item) => item['id'] == id).firstOrNull;
      if (ticket != null) {
        ticket['status'] = requests.last.data is Map
            ? (requests.last.data as Map)['status']?.toString() ?? ticket['status']
            : ticket['status'];
        return {'success': true, 'data': ticket};
      }
    }
    if (method == 'GET' && path == 'admin/support/playback/overview') {
      if (playbackDiagnosticsFails) {
        return {
          'success': false,
          'message': 'Diagnostics unavailable for this test.',
        };
      }
      return {
        'success': true,
        'data': playbackDiagnostics,
      };
    }
    if (method == 'GET' && path == 'admin/system-health') {
      return {
        'success': true,
        'data': {
          'overall_status': 'degraded',
          'generated_at': '2027-01-01T16:30:00Z',
          'checks': [
            {
              'key': 'application',
              'status': 'healthy',
              'summary': 'The protected ADMIN API request is being served.',
              'metrics': <String, dynamic>{},
            },
            {
              'key': 'queue_worker',
              'status': 'unmeasured',
              'summary': 'No worker-heartbeat contract is configured.',
              'metrics': <String, dynamic>{},
            },
            {
              'key': 'scheduler',
              'status': 'unmeasured',
              'summary': 'No scheduler heartbeat is configured.',
              'metrics': <String, dynamic>{},
            },
            {
              'key': 'push',
              'status': 'disabled',
              'summary': 'Push delivery is disabled.',
              'metrics': {'enabled': false, 'ready': false, 'provider': 'none'},
            },
            {
              'key': 'external_services',
              'status': 'unmeasured',
              'summary': 'No external health probes are configured.',
              'metrics': <String, dynamic>{},
            },
          ],
        },
      };
    }
    if (method == 'GET' && path == 'admin/billing/overview') {
      return {
        'success': true,
        'data': {
          'generated_at': '2027-01-01T16:30:00Z',
          'summary': {
            'wallet_count': 1,
            'transaction_count': 1,
            'active_plus_entitlements': 1,
            'subscription_event_count': 1,
          },
          'currency_totals': [
            {'currency': 'USD', 'wallet_count': 1, 'balance_cents': 1250, 'spendable_cents': 1000},
          ],
          'transaction_totals': [
            {'currency': 'USD', 'transaction_count': 1, 'credited_cents': 1250, 'debited_cents': 0},
          ],
          'commerce': {
            'purchases_enabled': false,
            'topups_available': false,
            'payment_settlement_available': false,
            'coupon_redemption_available': false,
            'automatic_wallet_renewal_available': false,
            'note': 'Top-up and payment settlement are not implemented in the current backend.',
          },
        },
      };
    }
    if (method == 'GET' && path == 'admin/billing/wallets') {
      return {
        'success': true,
        'data': {
          'items': [
            {
              'id': 'wallet-1',
              'user_id': '7',
              'user_name': 'Sample User',
              'user_email': 'sample.user@example.test',
              'currency': 'USD',
              'balance_cents': 1250,
              'spendable_cents': 1000,
              'status': 'active',
              'frozen': false,
              'revision': 2,
            },
          ],
          'pagination': {'page': 1, 'last_page': 1, 'total': 1},
        },
      };
    }
    if (method == 'GET' && path == 'admin/billing/transactions') {
      return {
        'success': true,
        'data': {
          'items': [
            {
              'id': 'transaction-1',
              'user_email': 'sample.user@example.test',
              'currency': 'USD',
              'type': 'topup',
              'source': 'internal',
              'amount_cents': 1250,
              'balance_after_cents': 1250,
              'reference': 'fixture-reference',
              'recorded_at': '2027-01-01T16:00:00Z',
            },
          ],
          'pagination': {'page': 1, 'last_page': 1, 'total': 1},
        },
      };
    }
    if (method == 'GET' && path == 'admin/billing/entitlements') {
      return {
        'success': true,
        'data': {
          'items': [
            {
              'user_email': 'sample.user@example.test',
              'code': 'ad_free',
              'status': 'active',
              'starts_at': '2026-12-01T10:00:00Z',
              'expires_at': '2027-02-01T10:00:00Z',
              'source': 'internal',
              'revision': 1,
            },
          ],
          'pagination': {'page': 1, 'last_page': 1, 'total': 1},
        },
      };
    }
    if (method == 'GET' && path == 'admin/billing/subscription-events') {
      return {
        'success': true,
        'data': {
          'items': [
            {
              'user_email': 'sample.user@example.test',
              'event_type': 'granted',
              'entitlement_code': 'ad_free',
              'source': 'internal',
              'projection_status': 'applied',
              'occurred_at': '2026-12-01T10:00:00Z',
            },
          ],
          'pagination': {'page': 1, 'last_page': 1, 'total': 1},
        },
      };
    }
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
          'summary': {
            'pending': 0,
            'processing': 0,
            'sent': 0,
            'failed': 0,
            'fcm_subscriptions': 0,
            'onesignal_subscriptions': 0,
          },
          'push_delivery_enabled': false,
          'push_provider': 'none',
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

    if (method == 'GET' && path == 'admin/devices') {
      return {
        'success': true,
        'data': {'items': devices},
      };
    }

    if (method == 'DELETE' && path.startsWith('admin/devices/')) {
      final deviceId = path.substring('admin/devices/'.length);
      devices.removeWhere((item) => item['device_id']?.toString() == deviceId);
      return {
        'success': true,
        'data': {'device_id': deviceId, 'deleted_device_records': 1},
      };
    }

    if (method == 'POST' && path.startsWith('admin/devices/')) {
      final segments = path.split('/');
      final action = segments.last;
      final deviceId = segments[segments.length - 2];
      final device = devices.cast<Map<String, dynamic>?>().firstWhere(
        (item) => item?['device_id']?.toString() == deviceId,
        orElse: () => null,
      );
      if (device != null) {
        device['access_status'] = action == 'block' ? 'blocked' : 'active';
        device['block_reason'] = action == 'block' && requests.last.data is Map
            ? (requests.last.data as Map)['reason']
            : null;
      }
      return {'success': true, 'data': {'device_id': deviceId, 'access_status': action == 'block' ? 'blocked' : 'active'}};
    }

    if (method == 'GET' && path == 'admin/releases') {
      return {
        'success': true,
        'data': {'items': releases},
      };
    }

    if (method == 'DELETE' && path.startsWith('admin/releases/')) {
      final id = path.substring('admin/releases/'.length);
      releases.removeWhere((item) => item['id']?.toString() == id);
      return {'success': true, 'data': {'id': id, 'deleted': true}};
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
    responses.add({
      'method': options.method.toUpperCase(),
      'path': path,
      'body': response,
    });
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
      restoreSessionOnCreate: false,
    );
    controller.session = const AdminSession(
      id: 'surface-owner',
      displayName: 'Surface Test Owner',
      email: 'surface-owner@example.test',
      role: 'owner',
      permissions: {
        'notifications.read',
        'notifications.publish',
        'notifications.delete',
        'releases.read',
        'releases.publish',
        'releases.block',
        'releases.restore',
        'releases.delete',
        'admins.read',
        'admins.update_permissions',
        'admins.revoke',
        'config.read',
        'config.write',
        'devices.read',
        'devices.block',
        'devices.restore',
        'devices.delete',
        'billing.read',
      },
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
  double height = 800,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  debugPrint(
    'ADMIN_SURFACE_MOUNT controller=${identityHashCode(harness.controller)} '
    'width=$width height=$height',
  );
  await tester.pumpWidget(RavenAdminApp(controller: harness.controller));
  await _pumpFrames(tester);
}



Finder _resourcePageIcon(IconData icon) => find.descendant(
      of: find.byKey(const ValueKey('admin-resource-page-scroll')),
      matching: find.byIcon(icon),
    );

Future<void> _pumpUntilFinder(
  WidgetTester tester,
  Finder finder, {
  int maxFrames = 40,
}) async {
  for (var frame = 0;
      frame < maxFrames && finder.evaluate().isEmpty;
      frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(
    finder,
    findsOneWidget,
    reason: 'The refreshed UI must render the requested action before it is used.',
  );
}

Future<void> _scrollResourcePageTo(
  WidgetTester tester,
  Finder target, {
  int maxScrolls = 24,
}) async {
  final pageScroll = find.byKey(
    const ValueKey('admin-resource-page-scroll'),
  );
  expect(pageScroll, findsOneWidget);

  final scrollables = find.descendant(
    of: pageScroll,
    matching: find.byType(Scrollable),
  );
  final scrollableCount = scrollables.evaluate().length;
  expect(scrollableCount, greaterThan(0));

  // The page ListView and editable TextFields can each own a Scrollable.
  // Select the page viewport by its largest viewportDimension instead of
  // assuming the first descendant is the outer resource-page ListView.
  Finder? pageScrollable;
  var largestViewport = -1.0;
  for (var index = 0; index < scrollableCount; index++) {
    final candidate = scrollables.at(index);
    final position = tester.state<ScrollableState>(candidate).position;
    if (position.hasViewportDimension &&
        position.viewportDimension > largestViewport) {
      largestViewport = position.viewportDimension;
      pageScrollable = candidate;
    }
  }
  expect(pageScrollable, isNotNull);

  // A successful edit/update can leave a SnackBar over the bottom of the
  // resource page. Dismiss current and queued feedback before trying to tap
  // the next record action; otherwise it can remain present but not hittable.
  final messengers = find.byType(ScaffoldMessenger);
  if (messengers.evaluate().isNotEmpty) {
    final messenger =
        tester.state<ScaffoldMessengerState>(messengers.first);
    messenger.removeCurrentSnackBar();
    messenger.clearSnackBars();
    await _pumpFrames(tester, frames: 6);
  }

  // The target may not be built until the page is scrolled to its section,
  // so locate the viewport from the stable page key rather than the target.
  await tester.scrollUntilVisible(
    target,
    260,
    scrollable: pageScrollable!,
    maxScrolls: maxScrolls,
    duration: const Duration(milliseconds: 80),
  );
  await _pumpFrames(tester, frames: 6);
  expect(
    target.hitTestable(),
    findsOneWidget,
    reason: 'The target must be visible inside the active admin resource page.',
  );
}

String _visibleTextSnapshot(WidgetTester tester) => find
    .byType(Text)
    .evaluate()
    .map((element) {
      final widget = element.widget as Text;
      return widget.data ?? widget.textSpan?.toPlainText() ?? '';
    })
    .where((value) => value.isNotEmpty)
    .join(' | ');

String _visibleIconSnapshot(WidgetTester tester) => find
    .byType(Icon)
    .evaluate()
    .map((element) =>
        (element.widget as Icon).icon?.codePoint.toRadixString(16) ?? 'none')
    .join(', ');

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
    'Mobile bottom navigation replaces More with direct Runtime settings',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      expect(find.text('المزيد'), findsNothing);
      expect(find.text('إعدادات النظام'), findsOneWidget);
      await _selectBottomDestination(tester, 'إعدادات النظام');
      expect(find.text('التحكم الفعلي في النظام'), findsOneWidget);
      expect(
        harness.adapter.requests.any((request) =>
            request.method == 'GET' &&
            request.path == 'admin/runtime-config'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Device list blocks a global installation and restores it',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const deviceId = 'd94b847a-155e-4f5e-b4d3-5b8dc82a3d85';
      harness.adapter.devices.add({
        'device_id': deviceId,
        'device_name': 'HONOR X9c',
        'platform': 'android',
        'linked_accounts': 2,
        'access_status': 'active',
        'stable_identity_available': true,
        'last_seen_at': '2026-12-28T10:00:00Z',
      });
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester);
      expect(find.text('الأجهزة'), findsOneWidget);
      await tester.tap(find.text('الأجهزة'));
      await _pumpFrames(tester);
      expect(find.textContaining('HONOR X9c'), findsOneWidget);
      expect(find.textContaining('بصمة ثابتة'), findsOneWidget);
      expect(find.byTooltip('حظر الجهاز'), findsOneWidget);

      await tester.tap(find.byTooltip('حظر الجهاز'));
      await _pumpFrames(tester);
      expect(
        find.textContaining('عبر بصمته الثابتة'),
        findsOneWidget,
      );
      final reason = _textFieldWithLabel('سبب الحظر');
      expect(reason, findsOneWidget);
      await tester.enterText(reason, 'Repeated abuse reports');
      await tester.pump();
      expect(
        tester.widget<TextField>(reason).controller?.text,
        'Repeated abuse reports',
      );
      final confirmBlock = find.text('تأكيد الحظر');
      await tester.ensureVisible(confirmBlock);
      final confirmButton = find.ancestor(
        of: confirmBlock,
        matching: find.byType(FilledButton),
      );
      expect(confirmButton, findsOneWidget);
      expect(tester.widget<FilledButton>(confirmButton).onPressed, isNotNull);
      await tester.tap(confirmBlock);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        harness.adapter.requests.any(
          (request) => request.method == 'POST' &&
              request.path == 'admin/devices/$deviceId/block',
        ),
        isTrue,
        reason: 'Confirming the reasoned block must call the ADMIN API.',
      );
      final blockRequest = harness.adapter.requests.lastWhere(
        (request) => request.method == 'POST' &&
            request.path == 'admin/devices/$deviceId/block',
      );
      expect(blockRequest.data['reason'], 'Repeated abuse reports');
      expect(find.byTooltip('فك حظر الجهاز'), findsOneWidget);

      await tester.tap(find.byTooltip('فك حظر الجهاز'));
      await _pumpFrames(tester);
      await tester.tap(find.text('فك الحظر'));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any((request) =>
          request.method == 'POST' &&
          request.path == 'admin/devices/$deviceId/restore'),
        isTrue,
      );
      expect(find.byTooltip('حظر الجهاز'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Device deletion is confirmed, cancels safely, and removes the device',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const deviceId = 'd94b847a-155e-4f5e-b4d3-5b8dc82a3d85';
      harness.adapter.devices.add({
        'device_id': deviceId,
        'device_name': 'HONOR X9c',
        'platform': 'android',
        'linked_accounts': 2,
        'installation_count': 3,
        'access_status': 'active',
        'stable_identity_available': true,
        'last_seen_at': '2026-12-29T21:00:00Z',
      });
      await _mountAtPhoneWidth(tester, harness);
      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester);
      await tester.tap(find.text('الأجهزة'));
      await _pumpFrames(tester);

      expect(find.byTooltip('حذف الجهاز'), findsOneWidget);
      await tester.tap(find.byTooltip('حذف الجهاز'));
      await _pumpFrames(tester);
      expect(find.text('حذف الجهاز نهائياً؟'), findsOneWidget);
      expect(find.textContaining('جميع معرّفات التثبيت'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.where((request) =>
            request.method == 'DELETE' &&
            request.path == 'admin/devices/$deviceId'),
        isEmpty,
      );
      expect(harness.adapter.devices, hasLength(1));

      await tester.tap(find.byTooltip('حذف الجهاز'));
      await _pumpFrames(tester);
      final confirm = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حذف الجهاز'),
      );
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await _pumpFrames(tester);

      expect(
        harness.adapter.requests.where((request) =>
            request.method == 'DELETE' &&
            request.path == 'admin/devices/$deviceId'),
        hasLength(1),
      );
      expect(harness.adapter.devices, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Device block warns when only an installation UUID is available',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const deviceId = 'c65b6c18-5ea2-460a-9f2a-16540b7b83ef';
      harness.adapter.devices.add({
        'device_id': deviceId,
        'device_name': 'Older Android install',
        'platform': 'android',
        'linked_accounts': 1,
        'access_status': 'active',
        'stable_identity_available': false,
        'last_seen_at': '2026-12-28T10:00:00Z',
      });
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester);
      await tester.tap(find.text('الأجهزة'));
      await _pumpFrames(tester);

      expect(find.textContaining('UUID التثبيت فقط'), findsOneWidget);
      await tester.tap(find.byTooltip('حظر الجهاز'));
      await _pumpFrames(tester);
      expect(
        find.textContaining('لا يرسل بصمة ثابتة'),
        findsOneWidget,
      );
      expect(
        find.textContaining('إعادة تثبيت التطبيق'),
        findsOneWidget,
      );
      await tester.tap(find.text('إلغاء'));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.where(
          (request) => request.method == 'POST' &&
              request.path == 'admin/devices/$deviceId/block',
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'System Health presents measured, disabled and unmeasured checks and refreshes',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester);
      await tester.tap(find.text('صحة النظام'));
      await _pumpFrames(tester);

      final page = find.byKey(const ValueKey('admin-system-health-page'));
      expect(page, findsOneWidget);
      expect(find.text('الحالة العامة'), findsOneWidget);
      expect(find.text('غير مقاس'), findsWidgets);
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'GET' &&
              request.path == 'admin/system-health',
        ),
        hasLength(1),
      );

      await tester.tap(find.byTooltip('تحديث صحة النظام'));
      await _pumpFrames(tester);

      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'GET' &&
              request.path == 'admin/system-health',
        ),
        hasLength(2),
      );

      // The FCM card is below the initial phone viewport; scroll it into
      // the lazy ListView before asserting its disabled status label.
      await tester.drag(page, const Offset(0, -560));
      await _pumpFrames(tester);
      expect(find.text('معطل'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Billing & Finance loads read-only ledger data and exposes its sections',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester);
      await tester.ensureVisible(find.text('المركز المالي'));
      await tester.tap(find.text('المركز المالي'));
      await _pumpFrames(tester);

      final overviewPage = find.byKey(const ValueKey('admin-billing-overview-tab'));
      expect(overviewPage, findsOneWidget);
      await tester.drag(overviewPage, const Offset(0, -1200));
      await _pumpFrames(tester);
      expect(find.text('الشراء وعمليات الشحن غير مفعّلة'), findsOneWidget);
      final financePaths = harness.adapter.requests
          .where((request) => request.path.startsWith('admin/billing/'))
          .map((request) => request.path)
          .toSet();
      expect(
        financePaths,
        containsAll({
          'admin/billing/overview',
          'admin/billing/wallets',
          'admin/billing/transactions',
          'admin/billing/entitlements',
          'admin/billing/subscription-events',
        }),
      );

      await tester.tap(find.text('المحافظ'));
      await _pumpFrames(tester);
      expect(find.byKey(const ValueKey('admin-billing-wallets-tab')), findsOneWidget);
      expect(find.text('Sample User'), findsOneWidget);

      final plusTab = find.widgetWithText(Tab, 'Plus');
      await tester.ensureVisible(plusTab);
      await tester.tap(plusTab);
      await _pumpFrames(tester);
      expect(find.byKey(const ValueKey('admin-billing-plus-tab')), findsOneWidget);
      expect(find.text('سجل أحداث الاشتراك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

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
      expect(request.data['minimum_supported_build'], isNull);
      expect(request.data['grace_period_hours'], 168);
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
    'Release composer can create an Android TV draft',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _mountAtPhoneWidth(tester, harness);

      await _selectBottomDestination(tester, 'الإصدارات');
      final platform = find.byWidgetPredicate(
        (widget) =>
            widget is DropdownButtonFormField<String> &&
            widget.decoration.labelText == 'المنصة',
      );
      expect(platform, findsOneWidget);
      await tester.ensureVisible(platform);
      await tester.tap(platform);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Android TV').last);
      await _pumpFrames(tester);

      expect(find.text('إضافة إصدار Android TV'), findsOneWidget);
      await tester.enterText(_textFieldWithLabel('رقم الإصدار'), '2.4.0-tv');
      await tester.enterText(_textFieldWithLabel('رقم البناء'), '1240');
      await tester.enterText(
        _textFieldWithLabel('رابط APK آمن HTTPS'),
        'https://downloads.example.test/raven23-tv-2.4.0.apk',
      );
      await tester.enterText(
        _textFieldWithLabel('ملاحظات الإصدار'),
        'Android TV release.',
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
      expect(request.data['platform'], 'android_tv');
      expect(request.data['version'], '2.4.0-tv');
      expect(request.data['build_number'], 1240);
      expect(request.data['grace_period_hours'], 168);
      expect(request.data['download_url'],
          'https://downloads.example.test/raven23-tv-2.4.0.apk');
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

      await _selectBottomDestination(tester, 'إعدادات النظام');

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


  testWidgets(
    'Announcement edit and deletion require explicit confirmation and persist',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.adapter.announcements.add({
        'id': '00000000-0000-4000-8000-000000000009',
        'title': 'Old announcement',
        'body': 'Old announcement body',
        'category': 'info',
        'status': 'published',
        'published_at': '2026-12-27T10:00:00Z',
      });
      expect(harness.controller.can('notifications.publish'), isTrue);
      expect(harness.controller.can('notifications.delete'), isTrue);
      debugPrint('ANNOUNCEMENT_TEST controller=${identityHashCode(harness.controller)}');
      await _mountAtPhoneWidth(tester, harness, height: 800);
      await _selectBottomDestination(tester, 'الإشعارات');
      final notificationResponse = harness.adapter.responses.lastWhere(
        (response) =>
            response['method'] == 'GET' &&
            response['path'] == 'admin/notifications',
      );
      final notificationEnvelope =
          Map<String, dynamic>.from(notificationResponse['body'] as Map);
      expect(notificationEnvelope['data'], isA<Map>());
      final notificationData =
          Map<String, dynamic>.from(notificationEnvelope['data'] as Map);
      expect(notificationData['announcements'], hasLength(1));
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'GET' && request.path == 'admin/notifications',
        ),
        isTrue,
      );
      expect(harness.adapter.announcements, hasLength(1));
      await _scrollResourcePageTo(tester, find.text('Old announcement'));
      debugPrint('NOTIFICATION_UI_TEXTS: ${_visibleTextSnapshot(tester)}');
      debugPrint('NOTIFICATION_UI_ICONS: ${_visibleIconSnapshot(tester)}');
      debugPrint('NOTIFICATION_RESPONSE: ${jsonEncode(notificationEnvelope)}');
      expect(find.text('Old announcement'), findsOneWidget);

      final edit = _resourcePageIcon(Icons.edit_outlined);
      await _scrollResourcePageTo(tester, edit);
      await tester.tap(edit);
      await _pumpFrames(tester, frames: 6);
      expect(find.text('تعديل الإعلان المنشور'), findsOneWidget);

      final announcementFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(announcementFields, findsNWidgets(2));
      final announcementTitle = announcementFields.at(0);
      final announcementBody = announcementFields.at(1);
      await tester.ensureVisible(announcementTitle);
      await tester.enterText(announcementTitle, 'Updated announcement');
      await tester.ensureVisible(announcementBody);
      await tester.enterText(announcementBody, 'Updated announcement body');
      tester.testTextInput.hide();
      await _pumpFrames(tester, frames: 4);
      final save = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حفظ التعديلات'),
      );
      await tester.tap(save);
      await _pumpFrames(tester);

      final updateRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'PATCH' &&
            request.path == 'admin/notifications/announcements/00000000-0000-4000-8000-000000000009',
      );
      expect(updateRequest.data['title'], 'Updated announcement');
      expect(updateRequest.data['body'], 'Updated announcement body');
      expect(updateRequest.data['category'], 'info');
      expect(harness.adapter.announcements.single['title'], 'Updated announcement');

      final delete = _resourcePageIcon(Icons.delete_outline);
      await _pumpUntilFinder(tester, delete);
      await _scrollResourcePageTo(tester, delete);
      await tester.tap(delete);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('سيُحذف الإعلان من صندوق المستخدمين. هذا لا يحذف سجلات تسليم Push.'), findsOneWidget);
      final cancel = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('إلغاء'),
      );
      await tester.tap(cancel);
      await _pumpFrames(tester, frames: 4);
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'DELETE' &&
              request.path == 'admin/notifications/announcements/00000000-0000-4000-8000-000000000009',
        ),
        isEmpty,
      );
      expect(harness.adapter.announcements, hasLength(1));

      final deleteAgain = _resourcePageIcon(Icons.delete_outline);
      await _scrollResourcePageTo(tester, deleteAgain);
      await tester.tap(deleteAgain);
      await _pumpFrames(tester, frames: 4);
      final confirmDelete = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حذف'),
      );
      await tester.tap(confirmDelete);
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'DELETE' &&
              request.path == 'admin/notifications/announcements/00000000-0000-4000-8000-000000000009',
        ),
        isTrue,
      );
      expect(harness.adapter.announcements, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Release draft edit and publish/block/restore actions are confirmed',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.adapter.releases.add({
        'id': 12,
        'platform': 'android',
        'channel': 'stable',
        'version': '1.0.0',
        'build_number': 100,
        'minimum_supported_build': null,
        'status': 'draft',
        'force_update': false,
        'download_url': 'https://downloads.example.test/raven.apk',
        'release_notes': 'Original notes',
      });
      expect(harness.controller.can('releases.publish'), isTrue);
      debugPrint('RELEASE_TEST controller=${identityHashCode(harness.controller)}');
      await _mountAtPhoneWidth(tester, harness, height: 800);
      await _selectBottomDestination(tester, 'الإصدارات');
      final releaseResponse = harness.adapter.responses.lastWhere(
        (response) =>
            response['method'] == 'GET' &&
            response['path'] == 'admin/releases',
      );
      final releaseEnvelope =
          Map<String, dynamic>.from(releaseResponse['body'] as Map);
      expect(releaseEnvelope['data'], isA<Map>());
      final releaseData =
          Map<String, dynamic>.from(releaseEnvelope['data'] as Map);
      expect(releaseData['items'], hasLength(1));
      expect(harness.adapter.releases.single['status'], 'draft');
      final editDraft = _resourcePageIcon(Icons.edit_outlined);
      await _scrollResourcePageTo(tester, editDraft);
      await tester.tap(editDraft);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('تعديل الإصدار'), findsOneWidget);

      final draftFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(draftFields, findsNWidgets(6));

      void setDialogText(int index, String value) {
        final field = tester.widget<TextField>(draftFields.at(index));
        final controller = field.controller;
        expect(controller, isNotNull);
        controller!.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
        field.onChanged?.call(value);
      }

      // The creation workflow separately covers keyboard input; this edit
      // workflow verifies the existing draft's validation and saved payload.
      setDialogText(0, '1.1.0');
      setDialogText(1, '110');
      setDialogText(2, '100');
      setDialogText(3, '168');
      setDialogText(4, 'https://downloads.example.test/raven-1.1.0.apk');
      setDialogText(5, 'Updated release notes');
      await _pumpFrames(tester, frames: 5);
      final saveChanges = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حفظ التعديلات'),
      );
      await tester.tap(saveChanges);
      await _pumpFrames(tester);

      final updateRequest = harness.adapter.requests.lastWhere(
        (request) => request.method == 'PUT' && request.path == 'admin/releases/12',
      );
      expect(updateRequest.data['version'], '1.1.0');
      expect(updateRequest.data['build_number'], 110);
      expect(
        updateRequest.data['download_url'],
        'https://downloads.example.test/raven-1.1.0.apk',
      );
      expect(updateRequest.data['release_notes'], 'Updated release notes');
      expect(updateRequest.data['minimum_supported_build'], 100);
      expect(updateRequest.data['grace_period_hours'], 168);

      final publishDraft = _resourcePageIcon(Icons.publish);
      await _pumpUntilFinder(tester, publishDraft);
      await _scrollResourcePageTo(tester, publishDraft);
      await tester.tap(publishDraft);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('تأكيد الإجراء'), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('إلغاء'),
      ));
      await _pumpFrames(tester, frames: 4);
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'POST' &&
              request.path == 'admin/releases/12/publish',
        ),
        isEmpty,
      );
      expect(harness.adapter.releases.single['status'], 'draft');

      final publishUpdated = _resourcePageIcon(Icons.publish);
      await _scrollResourcePageTo(tester, publishUpdated);
      await tester.tap(publishUpdated);
      await _pumpFrames(tester, frames: 4);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('تأكيد'),
      ));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'POST' &&
              request.path == 'admin/releases/12/publish',
        ),
        isTrue,
      );
      expect(harness.adapter.releases.single['status'], 'published');

      final blockRelease = _resourcePageIcon(Icons.block);
      await _pumpUntilFinder(tester, blockRelease);

      final releaseGetsBeforeBlock = harness.adapter.requests
          .where((request) =>
              request.method == 'GET' &&
              request.path == 'admin/releases')
          .length;
      expect(harness.controller.can('releases.restore'), isTrue);
      await _scrollResourcePageTo(tester, blockRelease);
      await tester.tap(blockRelease);
      await _pumpFrames(tester, frames: 4);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('تأكيد'),
      ));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'POST' &&
              request.path == 'admin/releases/12/block',
        ),
        isTrue,
      );
      expect(harness.adapter.releases.single['status'], 'blocked');
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'GET' && request.path == 'admin/releases',
        ).length,
        greaterThan(releaseGetsBeforeBlock),
        reason: 'The release list must refresh after a status mutation.',
      );

      // Editing is available even while blocked. The update must preserve
      // the blocked state, rather than silently publishing the release again.
      final editBlocked = _resourcePageIcon(Icons.edit_outlined);
      await _pumpUntilFinder(tester, editBlocked);
      await _scrollResourcePageTo(tester, editBlocked);
      await tester.tap(editBlocked);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('تعديل الإصدار'), findsOneWidget);
      final blockedFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      expect(blockedFields, findsNWidgets(6));
      await tester.enterText(blockedFields.at(0), '1.0.1');
      await tester.enterText(blockedFields.at(1), '101');
      await tester.enterText(
        blockedFields.at(4),
        'https://downloads.example.test/raven-1.0.1.apk',
      );
      final saveBlockedChanges = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حفظ التعديلات'),
      );
      await tester.ensureVisible(saveBlockedChanges);
      await tester.tap(saveBlockedChanges);
      await _pumpFrames(tester);
      expect(harness.adapter.releases.single['version'], '1.0.1');
      expect(harness.adapter.releases.single['status'], 'blocked');
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'PUT' && request.path == 'admin/releases/12',
        ),
        isTrue,
      );

      // Clear current and queued success feedback before waiting for the
      // refreshed blocked-release card. Waiting first can observe a transient
      // restore action while the route is still rebuilding after the POST.
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .clearSnackBars();
      await _pumpFrames(tester, frames: 5);

      final restoreRelease = _resourcePageIcon(Icons.restore);
      await _pumpUntilFinder(tester, restoreRelease);
      await _scrollResourcePageTo(tester, restoreRelease);
      await tester.tap(restoreRelease);
      await _pumpFrames(tester, frames: 4);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('تأكيد'),
      ));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'POST' &&
              request.path == 'admin/releases/12/restore',
        ),
        isTrue,
      );
      expect(harness.adapter.releases.single['status'], 'published');

      final deleteRelease = _resourcePageIcon(Icons.delete_outline);
      await _pumpUntilFinder(tester, deleteRelease);
      await _scrollResourcePageTo(tester, deleteRelease);
      await tester.tap(deleteRelease);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('حذف الإصدار نهائياً؟'), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حذف نهائياً'),
      ));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'DELETE' && request.path == 'admin/releases/12',
        ),
        isTrue,
      );
      expect(harness.adapter.releases, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Administrator permissions update and membership revoke are confirmed',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.adapter.administrators.add({
        'id': 55,
        'display_name': 'Delegated Admin',
        'name': 'Delegated Admin',
        'email': 'delegate@example.test',
        'role': 'administrator',
        'status': 'active',
        'permissions': ['dashboard.read'],
      });
      debugPrint('ADMINISTRATOR_TEST controller=${identityHashCode(harness.controller)}');
      await _mountAtPhoneWidth(tester, harness, height: 800);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      await tester.tap(find.text('المشرفون'));
      await _pumpFrames(tester);
      expect(find.text('Delegated Admin'), findsOneWidget);

      final editPermissions = _resourcePageIcon(Icons.tune);
      await _scrollResourcePageTo(tester, editPermissions);
      expect(editPermissions.hitTestable(), findsOneWidget);
      await tester.tap(editPermissions);
      await _pumpFrames(tester, frames: 6);
      expect(find.text('تعديل صلاحيات المشرف'), findsOneWidget);

      final usersRead = find.text('users.read');
      await tester.ensureVisible(usersRead);
      await tester.tap(usersRead);
      await _pumpFrames(tester, frames: 3);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('حفظ'),
      ));
      await _pumpFrames(tester);

      final permissionRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'PATCH' &&
            request.path == 'admin/administrators/55/permissions',
      );
      final savedPermissions = List<String>.from(
        permissionRequest.data['permissions'] as List,
      );
      expect(savedPermissions, contains('dashboard.read'));
      expect(savedPermissions, contains('users.read'));
      expect(harness.adapter.administrators.single['permissions'], contains('users.read'));

      final revoke = _resourcePageIcon(Icons.person_remove_alt_1_outlined);
      await _pumpUntilFinder(tester, revoke);
      await _scrollResourcePageTo(tester, revoke);
      await tester.tap(revoke);
      await _pumpFrames(tester, frames: 4);
      expect(find.text('إلغاء صلاحية المشرف؟'), findsOneWidget);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('رجوع'),
      ));
      await _pumpFrames(tester, frames: 12);
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'DELETE' &&
              request.path == 'admin/administrators/55',
        ),
        isEmpty,
      );
      expect(harness.adapter.administrators, hasLength(1));

      final revokeAgain = _resourcePageIcon(Icons.person_remove_alt_1_outlined);
      await _scrollResourcePageTo(tester, revokeAgain);
      await tester.tap(revokeAgain);
      await _pumpFrames(tester, frames: 4);
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('إلغاء الصلاحية'),
      ));
      await _pumpFrames(tester);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'DELETE' &&
              request.path == 'admin/administrators/55',
        ),
        isTrue,
      );
      expect(harness.adapter.administrators, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'Playback diagnostics page shows only the authorized aggregate API response',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'support-reader',
        displayName: 'Support Reader',
        email: 'support-reader@example.test',
        role: 'administrator',
        permissions: {'dashboard.read', 'support.playback.read'},
      );
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      final destination = find.text('تشخيص التشغيل');
      await tester.ensureVisible(destination);
      await tester.tap(destination);
      await _pumpFrames(tester);

      expect(find.byKey(const ValueKey('admin-playback-diagnostics-page')), findsOneWidget);
      expect(find.text('50'), findsOneWidget);
      expect(find.text('quickjs'), findsOneWidget);
      expect(find.text('buffering'), findsOneWidget);
      expect(find.text('tv'), findsOneWidget);
      expect(find.text('wifi'), findsOneWidget);
      expect(find.text('2.4.0 · 240 · android'), findsOneWidget);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'GET' &&
              request.path == 'admin/support/playback/overview' &&
              request.query['days'] == 7,
        ),
        isTrue,
      );
      expect(find.textContaining('private-channel'), findsNothing);
      expect(find.textContaining('tmdb'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Playback diagnostics hides metrics and groups when the backend suppresses a small cohort',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'support-reader',
        displayName: 'Support Reader',
        email: 'support-reader@example.test',
        role: 'administrator',
        permissions: {'dashboard.read', 'support.playback.read'},
      );
      harness.adapter.playbackDiagnostics = <String, dynamic>{
        'generated_at': '2027-01-01T16:30:00Z',
        'period_days': 7,
        'minimum_cohort': 10,
        'suppressed': true,
        'summary': null,
        'by_provider': <dynamic>[],
        'by_failure_category': <dynamic>[],
        'by_version': <dynamic>[],
        'by_surface': <dynamic>[],
        'by_platform': <dynamic>[],
      };
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      await tester.tap(find.text('تشخيص التشغيل'));
      await _pumpFrames(tester);

      expect(find.text('تم حجب النتائج لحماية الخصوصية'), findsOneWidget);
      expect(find.text('50'), findsNothing);
      expect(find.text('quickjs'), findsNothing);
      expect(find.byKey(const ValueKey('admin-playback-diagnostics-page')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Playback diagnostics destination and API are unavailable without its dedicated permission',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'basic-admin',
        displayName: 'Basic Admin',
        email: 'basic-admin@example.test',
        role: 'administrator',
        permissions: {'dashboard.read'},
      );
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      expect(find.text('تشخيص التشغيل'), findsNothing);
      await expectLater(
        harness.controller.loadResource(
          'admin/support/playback/overview',
          permission: 'support.playback.read',
        ),
        throwsA(isA<AdminApiException>()),
      );
      expect(
        harness.adapter.requests.any(
          (request) => request.path == 'admin/support/playback/overview',
        ),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );



  testWidgets(
    'Playback diagnostics displays a true empty state when the API returns no reports',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'support-reader',
        displayName: 'Support Reader',
        email: 'support-reader@example.test',
        role: 'administrator',
        permissions: {'dashboard.read', 'support.playback.read'},
      );
      harness.adapter.playbackDiagnostics = <String, dynamic>{
        'generated_at': '2027-01-01T16:30:00Z',
        'period_days': 7,
        'minimum_cohort': 10,
        'suppressed': false,
        'summary': <String, dynamic>{},
        'by_provider': <dynamic>[],
        'by_failure_category': <dynamic>[],
        'by_version': <dynamic>[],
        'by_surface': <dynamic>[],
        'by_platform': <dynamic>[],
      };
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      await tester.tap(find.text('تشخيص التشغيل'));
      await _pumpFrames(tester);

      expect(find.byKey(const ValueKey('admin-playback-diagnostics-page')), findsOneWidget);
      expect(find.text('لا توجد تقارير بعد'), findsOneWidget);
      expect(find.text('50'), findsNothing);
      expect(find.text('quickjs'), findsNothing);
      expect(
        harness.adapter.requests.any(
          (request) =>
              request.method == 'GET' &&
              request.path == 'admin/support/playback/overview',
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Playback diagnostics shows an API error state without exposing diagnostic data',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'support-reader',
        displayName: 'Support Reader',
        email: 'support-reader@example.test',
        role: 'administrator',
        permissions: {'dashboard.read', 'support.playback.read'},
      );
      harness.adapter.playbackDiagnosticsFails = true;
      await _mountAtPhoneWidth(tester, harness);

      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      await tester.tap(find.text('تشخيص التشغيل'));
      await _pumpFrames(tester);

      expect(find.byKey(const ValueKey('admin-playback-diagnostics-page')), findsOneWidget);
      expect(find.text('تعذر تحميل التقارير'), findsOneWidget);
      expect(find.text('50'), findsNothing);
      expect(find.text('quickjs'), findsNothing);
      expect(
        harness.adapter.requests.where(
          (request) =>
              request.method == 'GET' &&
              request.path == 'admin/support/playback/overview',
        ),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    },
  );


  testWidgets(
    'Support tickets inbox loads a case and sends a permission-gated admin reply',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'support-ticket-admin',
        displayName: 'Support Ticket Admin',
        email: 'support-ticket-admin@example.test',
        role: 'administrator',
        permissions: {
          'dashboard.read',
          'support.tickets.read',
          'support.tickets.reply',
          'support.tickets.manage',
        },
      );

      await _mountAtPhoneWidth(tester, harness);
      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      await tester.ensureVisible(find.text('تذاكر الدعم'));
      await tester.tap(find.text('تذاكر الدعم'));
      await _pumpFrames(tester);

      expect(find.byKey(const ValueKey('admin-support-tickets-page')), findsOneWidget);
      expect(find.text('Playback keeps buffering'), findsOneWidget);
      expect(
        harness.adapter.requests.any(
          (request) => request.method == 'GET' && request.path == 'admin/support/tickets',
        ),
        isTrue,
      );

      await tester.tap(find.text('Playback keeps buffering'));
      await _pumpFrames(tester);
      expect(find.text('The video stops after playback starts.'), findsOneWidget);

      await tester.enterText(
        _textFieldWithLabel('اكتب رد الدعم'),
        'Our support team is checking this playback report.',
      );
      await _pumpFrames(tester, frames: 2);
      await tester.tap(find.text('إرسال الرد'));
      await _pumpFrames(tester, frames: 8);

      final replyRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'POST' &&
            request.path.endsWith('/messages') &&
            request.path.startsWith('admin/support/tickets/'),
      );
      expect(
        (replyRequest.data as Map)['message'],
        'Our support team is checking this playback report.',
      );
      expect(find.text('Our support team is checking this playback report.'), findsOneWidget);

      // The read/reply/manage administrator must also be able to apply a
      // valid status transition from the real ticket detail dialog.
      final statusDropdown = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(DropdownButton<String>),
      );
      await tester.ensureVisible(statusDropdown);
      await tester.tap(statusDropdown);
      await _pumpFrames(tester, frames: 3);
      await tester.tap(find.text('تم الحل').last);
      await _pumpFrames(tester, frames: 8);
      final statusRequest = harness.adapter.requests.lastWhere(
        (request) =>
            request.method == 'PATCH' &&
            request.path.startsWith('admin/support/tickets/') &&
            request.path.endsWith('/status'),
      );
      expect((statusRequest.data as Map)['status'], 'resolved');
      expect(harness.adapter.supportTickets.single['status'], 'resolved');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Support tickets destination and API stay unavailable without the read permission',
    (tester) async {
      final harness = await _SurfaceHarness.create();
      addTearDown(harness.dispose);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      harness.controller.session = const AdminSession(
        id: 'basic-admin',
        displayName: 'Basic Admin',
        email: 'basic-admin@example.test',
        role: 'administrator',
        permissions: {'dashboard.read'},
      );
      await _mountAtPhoneWidth(tester, harness);
      await tester.tap(find.byTooltip('القائمة الجانبية'));
      await _pumpFrames(tester, frames: 6);
      expect(find.text('تذاكر الدعم'), findsNothing);
      await expectLater(
        harness.controller.loadResource(
          'admin/support/tickets',
          permission: 'support.tickets.read',
        ),
        throwsA(isA<AdminApiException>()),
      );
      expect(
        harness.adapter.requests.any((request) => request.path == 'admin/support/tickets'),
        isFalse,
      );
      expect(tester.takeException(), isNull);
    },
  );

}
