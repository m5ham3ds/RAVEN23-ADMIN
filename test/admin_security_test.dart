import 'package:flutter_test/flutter_test.dart';
import 'package:raven23_admin/admin_app.dart';

void main() {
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
