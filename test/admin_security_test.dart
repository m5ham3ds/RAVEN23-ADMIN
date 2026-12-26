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

class _JsonResponseAdapter implements HttpClientAdapter {
  _JsonResponseAdapter(this.body);

  final String body;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      body,
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('ADMIN authentication response contracts', () {
    test('stores a direct admin session when optional MFA is disabled', () async {
      final token = List.filled(64, 'a').join();
      final store = _MemoryAdminTokenStore();
      final dio = Dio(BaseOptions(baseUrl: 'https://raven23-backend.onrender.com/api/v1/'));
      dio.httpClientAdapter = _JsonResponseAdapter(
        '{"success":true,"mfa_required":false,"token":"$token","admin":{"id":"1","display_name":"Owner","email":"owner@example.test","role":"owner","permissions":[]}}',
      );
      final repository = AdminAuthRepository(
        apiClient: AdminApiClient(
          baseUri: AdminEnvironment.parseApiRoot(AdminEnvironment.defaultApiRoot)!,
          tokenStore: store,
          dio: dio,
        ),
        tokenStore: store,
      );

      final result = await repository.beginLogin(
        email: 'owner@example.test',
        password: 'not-recorded',
      );

      expect(result.id, isEmpty);
      expect(result.setupSecret, isNull);
      expect(result.session?.email, 'owner@example.test');
      expect(result.session?.isOwner, isTrue);
      expect(await store.read(), token);
    });
  });

  group('ADMIN security client contracts', () {
    test('defaults to the live RAVEN23 backend API root', () {
      expect(
        AdminEnvironment.defaultApiRoot,
        'https://raven23-backend.onrender.com/api/v1',
      );
      expect(
        AdminEnvironment.parseApiRoot(AdminEnvironment.defaultApiRoot),
        Uri.parse('https://raven23-backend.onrender.com/api/v1'),
      );
    });

    test('accepts only HTTPS API roots under /api/v1', () {
      expect(
        AdminEnvironment.parseApiRoot('https://api.example.test/api/v1'),
        isNotNull,
      );
      expect(
        AdminEnvironment.parseApiRoot('http://api.example.test/api/v1'),
        isNull,
      );
      expect(
        AdminEnvironment.parseApiRoot('https://api.example.test/'),
        isNull,
      );
      expect(
        AdminEnvironment.parseApiRoot(
          'https://user:pass@api.example.test/api/v1',
        ),
        isNull,
      );
      expect(
        AdminEnvironment.parseApiRoot(
          'https://api.example.test/api/v1?token=secret',
        ),
        isNull,
      );
    });

    test('allows admin paths but rejects user-auth and public paths', () {
      expect(
        AdminApiClient.validateAdminPath('admin/auth/login'),
        'admin/auth/login',
      );
      expect(
        AdminApiClient.validateAdminPath('/admin/users/{id}'),
        'admin/users/{id}',
      );
      expect(
        () => AdminApiClient.validateAdminPath('auth/login'),
        throwsArgumentError,
      );
      expect(
        () => AdminApiClient.validateAdminPath('user/profile'),
        throwsArgumentError,
      );
      expect(
        () => AdminApiClient.validateAdminPath('messages/active'),
        throwsArgumentError,
      );
    });

    test('rejects traversal, encoded paths and external URLs', () {
      expect(
        () => AdminApiClient.validateAdminPath('admin/../auth/login'),
        throwsArgumentError,
      );
      expect(
        () => AdminApiClient.validateAdminPath('admin/%2e%2e/auth/login'),
        throwsArgumentError,
      );
      expect(
        () => AdminApiClient.validateAdminPath('https://evil.test/admin'),
        throwsArgumentError,
      );
    });

    test('sends administrator permission edits through the protected PATCH route', () async {
      final store = _MemoryAdminTokenStore()..token = 'admin-session-token';
      final adapter = _JsonResponseAdapter('{"success":true}');
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://raven23-backend.onrender.com/api/v1/',
        ),
      )..httpClientAdapter = adapter;
      final client = AdminApiClient(
        baseUri: AdminEnvironment.parseApiRoot(
          AdminEnvironment.defaultApiRoot,
        )!,
        tokenStore: store,
        dio: dio,
      );

      await client.patchAdmin(
        'admin/administrators/7/permissions',
        data: {
          'permissions': ['dashboard.read', 'users.read'],
        },
      );

      expect(adapter.lastRequest?.method, 'PATCH');
      expect(
        adapter.lastRequest?.uri.path,
        '/api/v1/admin/administrators/7/permissions',
      );
      expect(
        adapter.lastRequest?.headers['Authorization'],
        'Bearer admin-session-token',
      );
    });

    test('PATCH still rejects paths outside the admin API namespace', () async {
      final store = _MemoryAdminTokenStore();
      final adapter = _JsonResponseAdapter('{"success":true}');
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://raven23-backend.onrender.com/api/v1/',
        ),
      )..httpClientAdapter = adapter;
      final client = AdminApiClient(
        baseUri: AdminEnvironment.parseApiRoot(
          AdminEnvironment.defaultApiRoot,
        )!,
        tokenStore: store,
        dio: dio,
      );

      await expectLater(
        client.patchAdmin('users/1/permissions', data: {'permissions': []}),
        throwsArgumentError,
      );
      expect(adapter.lastRequest, isNull);
    });

    test('limits administrator permissions to server-returned grants', () {
      final admin = AdminSession.fromJson({
        'id': 'admin-1',
        'email': 'support@example.test',
        'role': 'administrator',
        'permissions': ['users.read', 'audit.read'],
      });
      expect(admin.can('users.read'), isTrue);
      expect(admin.can('users.suspend'), isFalse);
    });

    test('owner convenience affects only UI permission checks', () {
      final owner = AdminSession.fromJson({
        'id': 'owner-1',
        'email': 'owner@example.test',
        'role': 'owner',
        'permissions': [],
      });
      expect(owner.isOwner, isTrue);
      expect(owner.can('admins.invite'), isTrue);
    });
  });
}
