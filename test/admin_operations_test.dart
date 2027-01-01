import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

class _MemoryAdminTokenStore implements AdminTokenStore {
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}

class _RecordingAdapter implements HttpClientAdapter {
  final String responseBody =
      '{"success":true,"data":{"settings":{"maintenance_mode":true,"maintenance_message":"Scheduled"}}}';
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      responseBody,
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Harness {
  _Harness({
    required this.controller,
    required this.adapter,
    required this.dio,
  });

  final AdminAppController controller;
  final _RecordingAdapter adapter;
  final Dio dio;

  static Future<_Harness> create(Set<String> permissions) async {
    final tokenStore = _MemoryAdminTokenStore()
      ..token = 'isolated-admin-session-token';
    final adapter = _RecordingAdapter();
    final dio = Dio(
      BaseOptions(baseUrl: 'https://api.example.test/api/v1/'),
    )..httpClientAdapter = adapter;
    final client = AdminApiClient(
      baseUri: Uri.parse('https://api.example.test/api/v1'),
      tokenStore: tokenStore,
      dio: dio,
    );
    final controller = AdminAppController(
      backendConfigured: true,
      apiClient: client,
      authRepository: null,
    );

    // The controller restores any previous session asynchronously. Let that
    // fail-closed initialization finish before assigning the test principal.
    await Future<void>.delayed(Duration.zero);
    controller.session = AdminSession(
      id: 'admin-17',
      displayName: 'Contract Test Admin',
      email: 'admin@example.test',
      role: 'administrator',
      permissions: permissions,
    );

    return _Harness(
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

Map<String, dynamic> _requestBody(RequestOptions request) {
  final raw = request.data;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is String) {
    final decoded = jsonDecode(raw);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
  }
  return <String, dynamic>{};
}

void _expectRequest(
  RequestOptions request, {
  required String method,
  required String path,
}) {
  expect(request.method, method);
  expect(request.uri.path, '/api/v1/$path');
  expect(
    request.headers['Authorization'],
    'Bearer isolated-admin-session-token',
  );
}

void main() {
  group('ADMIN operation API contracts', () {
    test('sends user lifecycle actions with the exact route and payload', () async {
      final harness = await _Harness.create({
        'users.suspend',
        'users.restore',
        'users.sessions.revoke',
        'users.subscription.manage',
        'users.delete',
        'users.warn',
      });
      addTearDown(harness.dispose);

      final controller = harness.controller;
      await controller.suspendUser('41', reason: '  policy violation  ');
      await controller.restoreUser('41');
      await controller.revokeUserSessions('41');
      await controller.updateUserEntitlement(
        '41',
        action: 'grant',
        days: 30,
      );
      await controller.deleteUser(
        '41',
        email: '  person@example.test  ',
        acknowledgeWalletCredit: true,
      );
      await controller.warnUser(
        '41',
        title: '  Account notice  ',
        body: '  Please review the community rules.  ',
      );

      final requests = harness.adapter.requests;
      expect(requests, hasLength(6));
      final expected = [
        ('POST', 'admin/users/41/suspend'),
        ('POST', 'admin/users/41/restore'),
        ('POST', 'admin/users/41/sessions/revoke'),
        ('POST', 'admin/users/41/entitlement'),
        ('DELETE', 'admin/users/41'),
        ('POST', 'admin/users/41/warning'),
      ];
      for (var index = 0; index < expected.length; index++) {
        _expectRequest(
          requests[index],
          method: expected[index].$1,
          path: expected[index].$2,
        );
      }

      expect(_requestBody(requests[0]), {'reason': 'policy violation'});
      expect(_requestBody(requests[3]), {'action': 'grant', 'days': 30});
      expect(_requestBody(requests[4]), {
        'confirm_email': 'person@example.test',
        'acknowledge_wallet_credit': true,
      });
      expect(_requestBody(requests[5]), {
        'title': 'Account notice',
        'body': 'Please review the community rules.',
      });
    });

    test('sends announcement and runtime settings mutations exactly', () async {
      final harness = await _Harness.create({
        'notifications.publish',
        'notifications.delete',
        'config.write',
      });
      addTearDown(harness.dispose);

      final controller = harness.controller;
      await controller.publishAnnouncement(
        title: '  Planned maintenance  ',
        body: '  Some features may be unavailable.  ',
        category: 'warning',
        targetUserId: 73,
      );
      await controller.updateAnnouncement(
        'notice-9',
        title: '  Service restored  ',
        body: '  Everything is operating normally.  ',
        category: 'info',
      );
      await controller.deleteAnnouncement('notice-9');
      final settings = await controller.updateRuntimeSettings(
        maintenanceMode: true,
        message: '  Scheduled maintenance  ',
      );

      final requests = harness.adapter.requests;
      expect(requests, hasLength(4));
      _expectRequest(
        requests[0],
        method: 'POST',
        path: 'admin/notifications/announcements',
      );
      _expectRequest(
        requests[1],
        method: 'PATCH',
        path: 'admin/notifications/announcements/notice-9',
      );
      _expectRequest(
        requests[2],
        method: 'DELETE',
        path: 'admin/notifications/announcements/notice-9',
      );
      _expectRequest(
        requests[3],
        method: 'PUT',
        path: 'admin/runtime-config',
      );

      expect(_requestBody(requests[0]), {
        'title': 'Planned maintenance',
        'body': 'Some features may be unavailable.',
        'category': 'warning',
        'target_user_id': 73,
      });
      expect(_requestBody(requests[1]), {
        'title': 'Service restored',
        'body': 'Everything is operating normally.',
        'category': 'info',
      });
      expect(_requestBody(requests[3]), {
        'maintenance_mode': true,
        'maintenance_message': 'Scheduled maintenance',
      });
      expect(settings, {
        'maintenance_mode': true,
        'maintenance_message': 'Scheduled',
      });
    });

    test('sends administrator and release management operations', () async {
      final harness = await _Harness.create({
        'admins.invite',
        'admins.update_permissions',
        'admins.revoke',
        'releases.publish',
        'releases.block',
        'releases.restore',
        'releases.delete',
      });
      addTearDown(harness.dispose);

      final controller = harness.controller;
      await controller.grantAdministrator(
        email: '  operator@example.test  ',
        permissions: ['users.read', 'audit.read', 'users.read'],
      );
      await controller.updateAdministratorPermissions(
        membershipId: '22',
        permissions: [
          'users.read',
          'audit.read',
          'system.health.read',
          'support.playback.read',
        ],
      );
      await controller.revokeAdministrator('22');
      await controller.createRelease(
        version: ' 2.4.0 ',
        buildNumber: 240,
        downloadUrl: ' https://downloads.example.test/raven23.apk ',
        releaseNotes: ' Maintenance and stability updates ',
        forceUpdate: false,
      );
      await controller.createRelease(
        platform: 'android_tv',
        version: ' 2.4.0-tv ',
        buildNumber: 1240,
        downloadUrl: ' https://downloads.example.test/raven23-tv.apk ',
        releaseNotes: ' Android TV release ',
        forceUpdate: false,
      );
      await controller.updateRelease(
        releaseId: 'release-8',
        platform: 'android',
        channel: 'stable',
        version: '2.4.1',
        buildNumber: 241,
        minimumSupportedBuild: 220,
        downloadUrl: 'https://downloads.example.test/raven23-2.4.1.apk',
        releaseNotes: 'Bug fixes',
        forceUpdate: true,
      );
      await controller.updateReleaseStatus('release-8', 'publish');
      await controller.updateReleaseStatus('release-8', 'block');
      await controller.updateReleaseStatus('release-8', 'restore');
      await controller.deleteRelease('release-8');

      final requests = harness.adapter.requests;
      expect(requests, hasLength(10));
      final expected = [
        ('POST', 'admin/administrators'),
        ('PATCH', 'admin/administrators/22/permissions'),
        ('DELETE', 'admin/administrators/22'),
        ('POST', 'admin/releases'),
        ('POST', 'admin/releases'),
        ('PUT', 'admin/releases/release-8'),
        ('POST', 'admin/releases/release-8/publish'),
        ('POST', 'admin/releases/release-8/block'),
        ('POST', 'admin/releases/release-8/restore'),
        ('DELETE', 'admin/releases/release-8'),
      ];
      for (var index = 0; index < expected.length; index++) {
        _expectRequest(
          requests[index],
          method: expected[index].$1,
          path: expected[index].$2,
        );
      }

      expect(_requestBody(requests[0]), {
        'email': 'operator@example.test',
        'permissions': ['users.read', 'audit.read'],
      });
      expect(_requestBody(requests[1])['permissions'], [
        'users.read',
        'audit.read',
        'system.health.read',
        'support.playback.read',
      ]);
      expect(_requestBody(requests[3]), {
        'platform': 'android',
        'channel': 'stable',
        'version': '2.4.0',
        'build_number': 240,
        'minimum_supported_build': null,
        'grace_period_hours': 168,
        'download_url': 'https://downloads.example.test/raven23.apk',
        'release_notes': 'Maintenance and stability updates',
        'force_update': false,
      });
      expect(_requestBody(requests[4]), {
        'platform': 'android_tv',
        'channel': 'stable',
        'version': '2.4.0-tv',
        'build_number': 1240,
        'minimum_supported_build': null,
        'grace_period_hours': 168,
        'download_url': 'https://downloads.example.test/raven23-tv.apk',
        'release_notes': 'Android TV release',
        'force_update': false,
      });
      expect(_requestBody(requests[5]), {
        'platform': 'android',
        'channel': 'stable',
        'version': '2.4.1',
        'build_number': 241,
        'minimum_supported_build': 220,
        'grace_period_hours': 168,
        'download_url': 'https://downloads.example.test/raven23-2.4.1.apk',
        'release_notes': 'Bug fixes',
        'force_update': true,
      });
    });

    test('loads read-only resources with permission and query parameters', () async {
      final harness = await _Harness.create({'audit.read'});
      addTearDown(harness.dispose);

      await harness.controller.loadResource(
        'admin/audit-logs',
        permission: 'audit.read',
        query: {'page': 2, 'per_page': 25},
      );

      expect(harness.adapter.requests, hasLength(1));
      final request = harness.adapter.requests.single;
      _expectRequest(
        request,
        method: 'GET',
        path: 'admin/audit-logs',
      );
      expect(request.queryParameters, {'page': 2, 'per_page': 25});
    });

    test('billing reads require the dedicated permission before network access', () async {
      final denied = await _Harness.create({'dashboard.read'});
      addTearDown(denied.dispose);

      await expectLater(
        denied.controller.loadResource(
          'admin/billing/overview',
          permission: 'billing.read',
        ),
        throwsA(isA<AdminApiException>()),
      );
      expect(denied.adapter.requests, isEmpty);

      final allowed = await _Harness.create({'billing.read'});
      addTearDown(allowed.dispose);
      await allowed.controller.loadResource(
        'admin/billing/overview',
        permission: 'billing.read',
        query: {'page': 2, 'per_page': 25},
      );
      expect(allowed.adapter.requests, hasLength(1));
      _expectRequest(
        allowed.adapter.requests.single,
        method: 'GET',
        path: 'admin/billing/overview',
      );
      expect(
        allowed.adapter.requests.single.queryParameters,
        {'page': 2, 'per_page': 25},
      );
    });

    test('denies every mutation before any network request when permission is absent', () async {
      final harness = await _Harness.create({'users.read'});
      addTearDown(harness.dispose);
      final controller = harness.controller;

      final deniedOperations = <Future<void> Function()>[
        () => controller.grantAdministrator(
              email: 'operator@example.test',
              permissions: ['users.read'],
            ),
        () => controller.suspendUser('41'),
        () => controller.restoreUser('41'),
        () => controller.revokeUserSessions('41'),
        () => controller.updateUserEntitlement(
              '41',
              action: 'grant',
              days: 30,
            ),
        () => controller.deleteUser(
              '41',
              email: 'person@example.test',
              acknowledgeWalletCredit: false,
            ),
        () => controller.warnUser(
              '41',
              title: 'Notice',
              body: 'Please review this account.',
            ),
        () => controller.publishAnnouncement(
              title: 'Notice',
              body: 'Service update',
              category: 'info',
            ),
        () => controller.updateAnnouncement(
              'notice-1',
              title: 'Notice',
              body: 'Service update',
              category: 'info',
            ),
        () => controller.deleteAnnouncement('notice-1'),
        () => controller.updateRuntimeSettings(
              maintenanceMode: true,
              message: 'Maintenance',
            ).then<void>((_) {}),
        () => controller.revokeAdministrator('22'),
        () => controller.updateAdministratorPermissions(
              membershipId: '22',
              permissions: ['users.read'],
            ),
        () => controller.createRelease(
              version: '2.4.0',
              buildNumber: 240,
              downloadUrl: 'https://downloads.example.test/raven23.apk',
              releaseNotes: 'Release',
              forceUpdate: false,
            ),
        () => controller.updateRelease(
              releaseId: 'release-8',
              platform: 'android',
              channel: 'stable',
              version: '2.4.1',
              buildNumber: 241,
              downloadUrl: 'https://downloads.example.test/raven23.apk',
              releaseNotes: 'Release',
              forceUpdate: false,
            ),
        () => controller.updateReleaseStatus('release-8', 'publish'),
        () => controller.updateReleaseStatus('release-8', 'block'),
        () => controller.updateReleaseStatus('release-8', 'restore'),
        () => controller.deleteRelease('release-8'),
        () => controller.loadResource(
              'admin/audit-logs',
              permission: 'audit.read',
            ).then<void>((_) {}),
      ];

      for (final operation in deniedOperations) {
        await expectLater(
          operation(),
          throwsA(isA<AdminApiException>()),
        );
      }
      expect(harness.adapter.requests, isEmpty);
    });

    test('sends device block and restore requests with exact permissions and payload', () async {
      final harness = await _Harness.create({
        'devices.read',
        'devices.block',
        'devices.restore',
      });
      addTearDown(harness.dispose);
      const deviceId = 'd94b847a-155e-4f5e-b4d3-5b8dc82a3d85';

      await harness.controller.loadResource('admin/devices', permission: 'devices.read');
      await harness.controller.updateDeviceAccessStatus(
        deviceId: deviceId,
        action: 'block',
        reason: '  repeated abuse  ',
      );
      await harness.controller.updateDeviceAccessStatus(
        deviceId: deviceId,
        action: 'restore',
      );

      expect(harness.adapter.requests, hasLength(3));
      _expectRequest(harness.adapter.requests[0], method: 'GET', path: 'admin/devices');
      _expectRequest(harness.adapter.requests[1], method: 'POST', path: 'admin/devices/$deviceId/block');
      expect(_requestBody(harness.adapter.requests[1]), {'reason': 'repeated abuse'});
      _expectRequest(harness.adapter.requests[2], method: 'POST', path: 'admin/devices/$deviceId/restore');
      expect(_requestBody(harness.adapter.requests[2]), isEmpty);
    });

    test('rejects invalid operation data before sending requests', () async {
      final harness = await _Harness.create({
        'users.subscription.manage',
        'notifications.publish',
        'admins.update_permissions',
        'releases.publish',
        'releases.block',
        'releases.restore',
        'devices.block',
        'devices.restore',
      });
      addTearDown(harness.dispose);
      final controller = harness.controller;

      await expectLater(
        controller.updateDeviceAccessStatus(
          deviceId: 'd94b847a-155e-4f5e-b4d3-5b8dc82a3d85',
          action: 'block',
        ),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateDeviceAccessStatus(
          deviceId: 'not-a-device-id',
          action: 'restore',
        ),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateUserEntitlement('41', action: 'extend', days: 30),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateUserEntitlement('41', action: 'grant', days: 0),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateAnnouncement(
          'notice-1',
          title: 'Valid title',
          body: 'Valid body',
          category: 'unknown',
        ),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateAdministratorPermissions(
          membershipId: '22',
          permissions: ['users.root'],
        ),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateRelease(
          releaseId: 'release-8',
          platform: 'android',
          channel: 'stable',
          version: '2.4.1',
          buildNumber: 241,
          minimumSupportedBuild: 242,
          gracePeriodHours: 72,
          downloadUrl: 'http://downloads.example.test/raven23.apk',
          releaseNotes: 'Release',
          forceUpdate: false,
        ),
        throwsA(isA<AdminApiException>()),
      );
      await expectLater(
        controller.updateReleaseStatus('release-8', 'delete'),
        throwsA(isA<AdminApiException>()),
      );

      expect(harness.adapter.requests, isEmpty);
    });
  });
}
