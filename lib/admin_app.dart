import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import 'admin_google_sign_in.dart';

const _accent = Color(0xFFFF0000);
const _page = Color(0xFF111111);
const _surface = Color(0xFF1A1A1A);
const _raised = Color(0xFF242424);
const _outline = Color(0xFF343434);
const _muted = Color(0xFFA3A3A3);

/// Completes only after the dialog route has finished leaving the overlay.
///
/// Text fields owned by the caller must remain alive until the reverse
/// transition removes their widgets from the tree.
Future<T?> _showDialogAndWaitForTransition<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  );
  final result = await navigator.push<T>(route);
  await route.completed;
  return result;
}

abstract final class AdminEnvironment {
  static const String defaultApiRoot =
      'https://raven23-backend.onrender.com/api/v1';

  static Uri? parseApiRoot(String raw, {bool debug = false}) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.isAbsolute || uri.host.isEmpty) return null;
    if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;

    final host = uri.host.toLowerCase();
    final local = host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2';
    final https = uri.scheme.toLowerCase() == 'https';
    final localDebugHttp =
        debug && uri.scheme.toLowerCase() == 'http' && local;
    if (!https && !localDebugHttp) return null;

    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    if (!path.endsWith('/api/v1')) return null;
    return uri.replace(path: path);
  }
}

abstract interface class AdminTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureAdminTokenStore implements AdminTokenStore {
  SecureAdminTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'raven23.admin.session.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class AdminApiException implements Exception {
  const AdminApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AdminApiClient {
  AdminApiClient({
    required Uri baseUri,
    required AdminTokenStore tokenStore,
    Dio? dio,
  })  : _tokenStore = tokenStore,
        _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: _baseUrl(baseUri),
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                sendTimeout: const Duration(seconds: 20),
                headers: const {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            );

  final AdminTokenStore _tokenStore;
  final Dio _dio;

  static String _baseUrl(Uri uri) {
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    return uri.replace(path: path).toString();
  }

  static String validateAdminPath(String path) {
    final normalized = path.startsWith('/') ? path.substring(1) : path;
    final safeCharacters = RegExp(r'^[A-Za-z0-9_./{}-]+$');
    if (!normalized.startsWith('admin/') ||
        !safeCharacters.hasMatch(normalized) ||
        normalized.contains('..') ||
        normalized.contains('//')) {
      throw ArgumentError.value(
        path,
        'path',
        'Only safe paths in the admin API namespace are allowed.',
      );
    }
    return normalized;
  }

  Future<dynamic> getAdmin(String path,
          {Map<String, dynamic>? queryParameters}) =>
      _request('GET', path, queryParameters: queryParameters);

  Future<dynamic> postAdmin(String path, {Object? data}) =>
      _request('POST', path, data: data);

  Future<dynamic> deleteAdmin(String path, {Object? data}) => _request('DELETE', path, data: data);
  Future<dynamic> putAdmin(String path, {Object? data}) => _request('PUT', path, data: data);

  Future<dynamic> patchAdmin(String path, {Object? data}) =>
      _request('PATCH', path, data: data);

  Future<dynamic> _request(String method, String path,
      {Object? data, Map<String, dynamic>? queryParameters}) async {
    final safePath = validateAdminPath(path);
    final token = await _tokenStore.read();
    final headers = <String, dynamic>{
      if (token != null && token.isNotEmpty)
        'Authorization': 'Bearer $token',
    };

    try {
      final response = await _dio.request<dynamic>(
        safePath,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method, headers: headers),
      );
      return response.data;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final responseBody = error.response?.data;
      final serverMessage = responseBody is Map
          ? responseBody['message']?.toString().trim()
          : null;
      final message = serverMessage != null && serverMessage.isNotEmpty
          ? serverMessage
          : status == 404 || status == 501
              ? 'The administrator API is not available on this backend yet.'
              : status == 401 || status == 403
                  ? 'Administrator access was rejected by the server.'
                  : status == 429
                      ? 'Too many requests. Try again later.'
                      : status != null && status >= 500
                          ? 'The RAVEN23 backend returned HTTP $status. The service may be deploying or the database schema may need its release migration.'
                          : switch (error.type) {
                              DioExceptionType.connectionTimeout =>
                                'Could not connect to the RAVEN23 backend before the connection timed out.',
                              DioExceptionType.sendTimeout =>
                                'The request timed out while being sent to the RAVEN23 backend.',
                              DioExceptionType.receiveTimeout =>
                                'The RAVEN23 backend did not respond before the request timed out.',
                              DioExceptionType.connectionError =>
                                'Could not reach the RAVEN23 backend. Check your internet connection and the configured API address.',
                              DioExceptionType.badCertificate =>
                                'The RAVEN23 backend TLS certificate could not be verified.',
                              DioExceptionType.cancel =>
                                'The request was cancelled before the backend completed it.',
                              _ =>
                                'The request could not reach or complete with the RAVEN23 backend.',
                            };
      throw AdminApiException(message, statusCode: status);
    }
  }
}

class AdminSession {
  const AdminSession({
    required this.id,
    required this.displayName,
    required this.email,
    required this.role,
    required this.permissions,
  });

  final String id;
  final String displayName;
  final String email;
  final String role;
  final Set<String> permissions;

  bool get isOwner => role.toLowerCase() == 'owner';

  // UI convenience only. The server repeats authorization on every request.
  bool can(String permission) => isOwner || permissions.contains(permission);

  factory AdminSession.fromJson(Map<String, dynamic> json) {
    final rawPermissions = json['permissions'];
    final permissions = rawPermissions is List
        ? rawPermissions.whereType<String>().toSet()
        : <String>{};
    return AdminSession(
      id: (json['id'] ?? '').toString(),
      displayName: (json['display_name'] ?? json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: (json['role'] ?? 'administrator').toString(),
      permissions: permissions,
    );
  }
}

class AdminLoginChallenge {
  const AdminLoginChallenge({
    required this.id,
    this.setupSecret,
    this.session,
  });

  // An empty ID means the server issued a direct session (MFA is disabled).
  final String id;
  final String? setupSecret;
  final AdminSession? session;
}

class AdminAuthRepository {
  AdminAuthRepository({
    required AdminApiClient apiClient,
    required AdminTokenStore tokenStore,
  })  : _apiClient = apiClient,
        _tokenStore = tokenStore;

  final AdminApiClient _apiClient;
  final AdminTokenStore _tokenStore;

  Future<AdminLoginChallenge> beginLogin({
    required String email,
    required String password,
  }) async {
    await _tokenStore.clear();
    final raw = await _apiClient.postAdmin(
      'admin/auth/login',
      data: {'email': email.trim(), 'password': password},
    );
    return _parseChallenge(raw);
  }

  Future<AdminLoginChallenge> beginGoogleLogin({
    required String idToken,
  }) async {
    if (idToken.trim().isEmpty) {
      throw const FormatException('Google did not return a valid ID token.');
    }
    await _tokenStore.clear();
    final raw = await _apiClient.postAdmin(
      'admin/auth/google',
      data: {'id_token': idToken},
    );
    return _parseChallenge(raw);
  }

  Future<AdminLoginChallenge> _parseChallenge(dynamic raw) async {
    final data = _unwrap(raw);
    final challenge = _asMap(data['challenge']);
    final challengeId =
        (challenge['id'] ?? data['challenge_id'] ?? '').toString();
    final requiredMfa =
        data['mfa_required'] == true || challenge.isNotEmpty;
    final setupRequired = data['mfa_setup_required'] == true;
    final setupSecret = (data['mfa_setup_secret'] ?? '').toString().trim();

    // Optional-MFA accounts receive a direct, independently scoped admin
    // session after server-side password/Google and membership validation.
    if (!requiredMfa) {
      final token = (data['token'] ?? '').toString();
      final admin = _asMap(data['admin']);
      if (token.isEmpty || admin.isEmpty) {
        throw const FormatException(
          'The server did not return a complete administrator session.',
        );
      }
      final session = AdminSession.fromJson(admin);
      if (session.id.isEmpty || session.email.isEmpty) {
        throw const FormatException(
          'The server returned an incomplete administrator identity.',
        );
      }
      await _tokenStore.write(token);
      return AdminLoginChallenge(id: '', session: session);
    }

    if (challengeId.isEmpty) {
      throw const FormatException(
        'The server did not return a valid administrator MFA challenge.',
      );
    }
    if (setupRequired && setupSecret.isEmpty) {
      throw const FormatException(
        'The server requires authenticator enrollment but did not return an enrollment key.',
      );
    }

    return AdminLoginChallenge(
      id: challengeId,
      setupSecret: setupRequired ? setupSecret : null,
    );
  }

  Future<AdminSession> verifyMfa({
    required String challengeId,
    required String code,
  }) async {
    final raw = await _apiClient.postAdmin(
      'admin/auth/mfa/verify',
      data: {'challenge_id': challengeId, 'code': code.trim()},
    );
    final data = _unwrap(raw);
    final token = (data['token'] ?? '').toString();
    final admin = _asMap(data['admin']);
    if (token.isEmpty || admin.isEmpty) {
      throw const FormatException(
        'The server response did not contain a verified administrator session.',
      );
    }
    final session = AdminSession.fromJson(admin);
    if (session.id.isEmpty || session.email.isEmpty) {
      throw const FormatException(
        'The server returned an incomplete administrator identity.',
      );
    }
    await _tokenStore.write(token);
    return session;
  }

  Future<AdminSession?> restoreSession() async {
    final token = await _tokenStore.read();
    if (token == null || token.isEmpty) return null;
    try {
      final data = _unwrap(await _apiClient.getAdmin('admin/auth/me'));
      final admin = _asMap(data['admin']).isNotEmpty
          ? _asMap(data['admin'])
          : data;
      final session = AdminSession.fromJson(admin);
      if (session.id.isEmpty || session.email.isEmpty) {
        await _tokenStore.clear();
        return null;
      }
      return session;
    } on AdminApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await _tokenStore.clear();
        return null;
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await _apiClient.postAdmin('admin/auth/logout');
    } finally {
      await _tokenStore.clear();
    }
  }

  Map<String, dynamic> _unwrap(dynamic raw) {
    final root = _asMap(raw);
    if (root['success'] == false) {
      throw const FormatException('Administrator authentication was rejected.');
    }
    final data = _asMap(root['data']);
    return data.isEmpty ? root : data;
  }

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map<String, dynamic> ? value : <String, dynamic>{};
}

class AdminAppController extends ChangeNotifier {
  AdminAppController({
    required this.backendConfigured,
    required this.apiClient,
    required this.authRepository,
    bool restoreSessionOnCreate = true,
  }) {
    if (restoreSessionOnCreate) {
      unawaited(restoreSession());
    } else {
      isRestoring = false;
    }
  }

  final bool backendConfigured;
  final AdminApiClient? apiClient;
  final AdminAuthRepository? authRepository;

  Locale _locale = const Locale('ar');
  Locale get locale => _locale;

  bool isRestoring = true;
  bool isBusy = false;
  String? errorMessage;
  String? challengeId;
  String? mfaSetupSecret;
  AdminSession? session;

  final AdminGoogleIdentityClient _googleIdentity = AdminGoogleIdentityClient();

  bool can(String permission) => session?.can(permission) ?? false;

  void toggleLocale() {
    _locale = _locale.languageCode == 'ar'
        ? const Locale('en')
        : const Locale('ar');
    notifyListeners();
  }

  void cancelMfa() {
    if (isBusy) return;
    challengeId = null;
    mfaSetupSecret = null;
    errorMessage = null;
    notifyListeners();
  }

  Future<void> restoreSession() async {
    isRestoring = true;
    notifyListeners();
    try {
      session = await authRepository?.restoreSession();
    } catch (_) {
      // Fail closed. A cached token/role cannot open the app offline.
      session = null;
      errorMessage = 'تعذر التحقق من جلسة الإدارة. اتصل بالخادم ثم حاول مجدداً.';
    } finally {
      isRestoring = false;
      notifyListeners();
    }
  }

  Future<void> beginLogin({
    required String email,
    required String password,
  }) async {
    if (!backendConfigured || authRepository == null) {
      errorMessage = 'عنوان واجهة الإدارة غير مضبوط في نسخة التطبيق.';
      notifyListeners();
      return;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final challenge = await authRepository!.beginLogin(
        email: email,
        password: password,
      );
      session = challenge.session;
      challengeId = challenge.session == null ? challenge.id : null;
      mfaSetupSecret = challenge.setupSecret;
    } catch (error) {
      errorMessage = error.toString();
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> beginGoogleLogin() async {
    if (!backendConfigured || authRepository == null) {
      errorMessage = 'عنوان واجهة الإدارة غير مضبوط في نسخة التطبيق.';
      notifyListeners();
      return;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      final idToken = await _googleIdentity.authenticate();
      final challenge = await authRepository!.beginGoogleLogin(idToken: idToken);
      session = challenge.session;
      challengeId = challenge.session == null ? challenge.id : null;
      mfaSetupSecret = challenge.setupSecret;
    } catch (error) {
      final details = error.toString();
      final likelyOAuthConfiguration = details.contains('[16]') ||
          details.contains('Account reauth failed') ||
          details.contains('GoogleSignInExceptionCode.canceled');
      errorMessage = likelyOAuthConfiguration
          ? 'تعذر إكمال تسجيل Google قبل الوصول إلى خادم RAVEN23. تحقق من OAuth Android للحزمة com.m5ham3ds.raven23admin وبصمة SHA-1 الخاصة بهذه النسخة، ثم أعد المحاولة.\\n$details'
          : details;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> verifyMfa(String code) async {
    final challenge = challengeId;
    if (challenge == null || authRepository == null) {
      errorMessage = 'ابدأ تسجيل الدخول من جديد.';
      notifyListeners();
      return;
    }
    isBusy = true;
    errorMessage = null;
    notifyListeners();
    try {
      session = await authRepository!.verifyMfa(
        challengeId: challenge,
        code: code,
      );
      challengeId = null;
      mfaSetupSecret = null;
    } catch (error) {
      errorMessage = error.toString();
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  Future<void> grantAdministrator({
    required String email,
    required List<String> permissions,
  }) async {
    if (!can('admins.invite')) {
      throw const AdminApiException('Administrator grant permission is required.');
    }
    if (email.trim().isEmpty || permissions.isEmpty) {
      throw const AdminApiException('Enter an existing RAVEN23 email and select at least one permission.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/administrators',
      data: {
        'email': email.trim(),
        'permissions': permissions.toSet().toList(),
      },
    );
  }

  Future<void> suspendUser(String id, {String? reason}) async {
    if (!can('users.suspend')) {
      throw const AdminApiException('User suspension permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/users/$id/suspend',
      data: {'reason': reason?.trim()},
    );
  }

  Future<void> restoreUser(String id) async {
    if (!can('users.restore')) {
      throw const AdminApiException('User restoration permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin('admin/users/$id/restore');
  }

  Future<void> revokeUserSessions(String id) async {
    if (!can('users.sessions.revoke')) {
      throw const AdminApiException('Session revocation permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin('admin/users/$id/sessions/revoke');
  }

  Future<void> updateUserEntitlement(
    String id, {
    required String action,
    int? days,
  }) async {
    if (!can('users.subscription.manage')) {
      throw const AdminApiException('Subscription permission is required.');
    }
    if (action != 'grant' && action != 'revoke') {
      throw const AdminApiException('Invalid subscription action.');
    }
    if (action == 'grant' && (days == null || days < 1 || days > 3650)) {
      throw const AdminApiException(
        'Subscription duration must be between 1 and 3650 days.',
      );
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/users/$id/entitlement',
      data: {
        'action': action,
        if (days != null) 'days': days,
      },
    );
  }

  Future<void> deleteUser(
    String id, {
    required String email,
    required bool acknowledgeWalletCredit,
  }) async {
    if (!can('users.delete')) {
      throw const AdminApiException('User deletion permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin(
      'admin/users/$id',
      data: {
        'confirm_email': email.trim(),
        'acknowledge_wallet_credit': acknowledgeWalletCredit,
      },
    );
  }

  Future<void> warnUser(
    String id, {
    required String title,
    required String body,
  }) async {
    if (!can('users.warn')) {
      throw const AdminApiException('User warning permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/users/$id/warning',
      data: {
        'title': title.trim(),
        'body': body.trim(),
      },
    );
  }

  Future<void> publishAnnouncement({
    required String title,
    required String body,
    required String category,
    int? targetUserId,
  }) async {
    if (!can('notifications.publish')) {
      throw const AdminApiException('Notification publishing permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/notifications/announcements',
      data: {
        'title': title.trim(),
        'body': body.trim(),
        'category': category,
        if (targetUserId != null) 'target_user_id': targetUserId,
      },
    );
  }

  Future<void> updateAnnouncement(
    String id, {
    required String title,
    required String body,
    required String category,
  }) async {
    if (!can('notifications.publish')) {
      throw const AdminApiException('Announcement edit permission is required.');
    }
    if (id.trim().isEmpty || title.trim().length < 2 || body.trim().length < 2 ||
        !const {'info', 'warning', 'security', 'update'}.contains(category)) {
      throw const AdminApiException('Invalid announcement details.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.patchAdmin(
      'admin/notifications/announcements/$id',
      data: {
        'title': title.trim(),
        'body': body.trim(),
        'category': category,
      },
    );
  }

  Future<void> deleteAnnouncement(String id) async {
    if (!can('notifications.delete')) {
      throw const AdminApiException('Notification deletion permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin('admin/notifications/announcements/$id');
  }

  Future<Map<String, dynamic>> sendPushNotification({
    required String title,
    required String body,
    required String audience,
    String? targetEmail,
  }) async {
    if (!can('notifications.push')) {
      throw const AdminApiException('Push notification permission is required.');
    }
    if (title.trim().length < 2 ||
        title.trim().length > 100 ||
        body.trim().length < 2 ||
        body.trim().length > 1000 ||
        !const {'all', 'user'}.contains(audience) ||
        (audience == 'user' &&
            (targetEmail == null || targetEmail.trim().isEmpty))) {
      throw const AdminApiException('Invalid Push notification details or audience.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    final response = await client.postAdmin(
      'admin/notifications/push',
      data: {
        'title': title.trim(),
        'body': body.trim(),
        'audience': audience,
        if (audience == 'user') 'target_email': targetEmail!.trim(),
      },
    );
    final data = response is Map ? response['data'] : null;
    if (data is! Map) {
      throw const AdminApiException('The backend did not return a Push campaign result.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> updateRuntimeSettings({
    required bool maintenanceMode,
    required String message,
  }) async {
    if (!can('config.write')) {
      throw const AdminApiException('Runtime settings write permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    final response = await client.putAdmin(
      'admin/runtime-config',
      data: {
        'maintenance_mode': maintenanceMode,
        'maintenance_message': message.trim(),
      },
    );
    final data = response is Map ? response['data'] : null;
    final settings = data is Map ? data['settings'] : null;
    return settings is Map
        ? Map<String, dynamic>.from(settings)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> createAppConfigDraft(
    Map<String, dynamic> payload,
  ) async {
    if (!can('config.publish')) {
      throw const AdminApiException('App configuration publication permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    final response = await client.postAdmin(
      'admin/app-config/drafts',
      data: {'schema_version': 1, 'payload': payload},
    );
    final data = response is Map ? response['data'] : null;
    final revision = data is Map ? data['revision'] : null;
    if (revision is! Map) {
      throw const AdminApiException('The backend did not return the created configuration draft.');
    }
    return Map<String, dynamic>.from(revision);
  }

  Future<Map<String, dynamic>> updateAppConfigDraft({
    required int revisionId,
    required Map<String, dynamic> payload,
  }) async {
    if (!can('config.publish')) {
      throw const AdminApiException('App configuration publication permission is required.');
    }
    if (revisionId < 1) {
      throw const AdminApiException('A valid draft revision is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    final response = await client.putAdmin(
      'admin/app-config/drafts/$revisionId',
      data: {'payload': payload},
    );
    final data = response is Map ? response['data'] : null;
    final revision = data is Map ? data['revision'] : null;
    if (revision is! Map) {
      throw const AdminApiException('The backend did not return the updated configuration draft.');
    }
    return Map<String, dynamic>.from(revision);
  }

  Future<void> publishAppConfigDraft(int revisionId) async {
    if (!can('config.publish')) {
      throw const AdminApiException('App configuration publication permission is required.');
    }
    if (revisionId < 1) {
      throw const AdminApiException('A valid draft revision is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin('admin/app-config/drafts/$revisionId/publish');
  }

  Future<void> restoreAppConfigRevision(int revisionId) async {
    if (!can('config.publish')) {
      throw const AdminApiException('App configuration publication permission is required.');
    }
    if (revisionId < 1) {
      throw const AdminApiException('A valid published revision is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin('admin/app-config/$revisionId/restore');
  }

  Future<void> revokeAdministrator(String membershipId) async {
    if (!can('admins.revoke')) {
      throw const AdminApiException('Administrator revoke permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin('admin/administrators/$membershipId');
  }

  Future<void> updateAdministratorPermissions({
    required String membershipId,
    required List<String> permissions,
  }) async {
    if (!can('admins.update_permissions')) {
      throw const AdminApiException('Administrator permission-edit access is required.');
    }
    const allowed = <String>{
      'dashboard.read', 'users.read', 'users.suspend', 'users.restore',
      'users.sessions.revoke', 'users.delete', 'users.subscription.manage', 'users.warn',
      'devices.read', 'devices.block', 'devices.restore', 'devices.delete',
      'notifications.read', 'notifications.publish', 'notifications.push', 'notifications.delete',
      'releases.read', 'releases.publish', 'releases.block', 'releases.restore',
      'releases.delete',
      'config.read', 'config.write', 'config.publish', 'system.maintenance', 'admins.read',
      'admins.invite', 'admins.update_permissions', 'admins.revoke', 'audit.read',
    };
    final selected = permissions.toSet();
    if (membershipId.trim().isEmpty || selected.isEmpty ||
        !allowed.containsAll(selected)) {
      throw const AdminApiException('Invalid administrator permission selection.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.patchAdmin(
      'admin/administrators/$membershipId/permissions',
      data: {'permissions': selected.toList()},
    );
  }

  Future<void> createRelease({
    required String version,
    required int buildNumber,
    int? minimumSupportedBuild,
    int gracePeriodHours = 168,
    required String downloadUrl,
    required String releaseNotes,
    required bool forceUpdate,
    String platform = 'android',
  }) async {
    if (!const {'android', 'android_tv'}.contains(platform)) {
      throw const AdminApiException('Unsupported release platform.');
    }
    if (!can('releases.publish')) {
      throw const AdminApiException('Release management permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/releases',
      data: {
        'platform': platform,
        'channel': 'stable',
        'version': version.trim(),
        'build_number': buildNumber,
        'minimum_supported_build': minimumSupportedBuild,
        'grace_period_hours': gracePeriodHours,
        'download_url': downloadUrl.trim(),
        'release_notes': releaseNotes.trim(),
        'force_update': forceUpdate,
      },
    );
  }

  Future<void> updateRelease({
    required String releaseId,
    required String platform,
    required String channel,
    required String version,
    required int buildNumber,
    int? minimumSupportedBuild,
    int gracePeriodHours = 168,
    required String downloadUrl,
    required String releaseNotes,
    required bool forceUpdate,
  }) async {
    if (!can('releases.publish')) {
      throw const AdminApiException('Release edit permission is required.');
    }
    if (releaseId.trim().isEmpty || buildNumber < 1 ||
        gracePeriodHours < 0 || gracePeriodHours > 2160 ||
        (minimumSupportedBuild != null &&
            (minimumSupportedBuild < 1 || minimumSupportedBuild > buildNumber))) {
      throw const AdminApiException('Invalid release metadata.');
    }
    final uri = Uri.tryParse(downloadUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw const AdminApiException('A valid HTTPS download URL is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.putAdmin(
      'admin/releases/$releaseId',
      data: {
        'platform': platform,
        'channel': channel,
        'version': version.trim(),
        'build_number': buildNumber,
        'minimum_supported_build': minimumSupportedBuild,
        'grace_period_hours': gracePeriodHours,
        'download_url': downloadUrl.trim(),
        'release_notes': releaseNotes.trim(),
        'force_update': forceUpdate,
      },
    );
  }

  Future<void> deleteRelease(String releaseId) async {
    if (!can('releases.delete')) {
      throw const AdminApiException('Release deletion permission is required.');
    }
    if (releaseId.trim().isEmpty) {
      throw const AdminApiException('Invalid release ID.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin('admin/releases/$releaseId');
  }

  Future<void> updateReleaseStatus(String releaseId, String action) async {
    const actions = {'publish', 'block', 'restore'};
    if (!actions.contains(action)) {
      throw const AdminApiException('Invalid release action.');
    }
    final permission = switch (action) {
      'publish' => 'releases.publish',
      'block' => 'releases.block',
      _ => 'releases.restore',
    };
    if (!can(permission)) {
      throw const AdminApiException('Release action permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin('admin/releases/$releaseId/$action');
  }


  Future<void> updateDeviceAccessStatus({
    required String deviceId,
    required String action,
    String? reason,
  }) async {
    const actions = {'block', 'restore'};
    if (!actions.contains(action) ||
        deviceId.length != 36 ||
        !RegExp(r'^[0-9a-fA-F-]+$').hasMatch(deviceId)) {
      throw const AdminApiException('Invalid device access operation.');
    }

    final permission =
        action == 'block' ? 'devices.block' : 'devices.restore';
    if (!can(permission)) {
      throw const AdminApiException(
        'Device access permission is required.',
      );
    }
    if (action == 'block' &&
        (reason == null ||
            reason.trim().length < 2 ||
            reason.trim().length > 500)) {
      throw const AdminApiException(
        'A device block reason between 2 and 500 characters is required.',
      );
    }

    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.postAdmin(
      'admin/devices/$deviceId/$action',
      data: action == 'block' ? {'reason': reason!.trim()} : null,
    );
  }

  Future<void> deleteDevice(String deviceId) async {
    if (deviceId.length != 36 ||
        !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(deviceId)) {
      throw const AdminApiException('Invalid device identifier.');
    }
    if (!can('devices.delete')) {
      throw const AdminApiException('Device deletion permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin('admin/devices/$deviceId');
  }

  Future<dynamic> loadResource(
    String endpoint, {
    required String permission,
    Map<String, dynamic>? query,
  }) async {
    if (!can(permission)) {
      throw const AdminApiException(
        'This administrator does not have permission to view the section.',
      );
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    return client.getAdmin(endpoint, queryParameters: query);
  }

  Future<void> logout() async {
    isBusy = true;
    notifyListeners();
    try {
      await authRepository?.logout();
    } catch (_) {
      // Local token removal is guaranteed by the repository's finally block.
    }
    try {
      // Clear Credential Manager's account relationship as well as the ADMIN
      // bearer session so the next Google authentication is a fresh flow.
      await _googleIdentity.signOut();
    } catch (_) {
      // A Google sign-out failure must not keep the administrator logged in.
    } finally {
      session = null;
      challengeId = null;
      mfaSetupSecret = null;
      isBusy = false;
      notifyListeners();
    }
  }
}

String adminText(BuildContext context, String arabic, String english) {
  return Localizations.localeOf(context).languageCode == 'ar'
      ? arabic
      : english;
}

class RavenAdminBootstrap extends StatefulWidget {
  const RavenAdminBootstrap({super.key});

  @override
  State<RavenAdminBootstrap> createState() => _RavenAdminBootstrapState();
}

class _RavenAdminBootstrapState extends State<RavenAdminBootstrap> {
  late final AdminAppController _controller;

  @override
  void initState() {
    super.initState();
    const apiRoot = String.fromEnvironment(
      'RAVEN23_ADMIN_API_URL',
      defaultValue: AdminEnvironment.defaultApiRoot,
    );
    final apiUri = AdminEnvironment.parseApiRoot(apiRoot, debug: !bool.fromEnvironment('dart.vm.product'));
    final tokenStore = SecureAdminTokenStore();
    final client =
        apiUri == null ? null : AdminApiClient(baseUri: apiUri, tokenStore: tokenStore);
    final auth = client == null
        ? null
        : AdminAuthRepository(apiClient: client, tokenStore: tokenStore);
    _controller = AdminAppController(
      backendConfigured: client != null,
      apiClient: client,
      authRepository: auth,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RavenAdminApp(controller: _controller);
}

/// The ADMIN application view, separated from secure-storage bootstrap so the
/// real navigation and responsive layouts can be exercised in widget tests.
class RavenAdminApp extends StatefulWidget {
  const RavenAdminApp({
    required this.controller,
    super.key,
  });

  final AdminAppController controller;

  @override
  State<RavenAdminApp> createState() => _RavenAdminAppState();
}

class _RavenAdminAppState extends State<RavenAdminApp> {
  late Locale _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.controller.locale;
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant RavenAdminApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_handleControllerChange);
    _locale = widget.controller.locale;
    widget.controller.addListener(_handleControllerChange);
  }

  void _handleControllerChange() {
    final nextLocale = widget.controller.locale;
    if (!mounted || nextLocale == _locale) return;
    setState(() => _locale = nextLocale);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AdminAppController>.value(
      value: widget.controller,
      child: MaterialApp(
        title: 'RAVEN23 ADMIN',
        debugShowCheckedModeBanner: false,
        theme: _adminTheme(),
        locale: _locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _AdminAppHome(),
      ),
    );
  }
}

/// Keeps session routing reactive inside the existing Navigator instead of
/// rebuilding MaterialApp (and replacing its Navigator) for every API update.
class _AdminAppHome extends StatelessWidget {
  const _AdminAppHome();

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminAppController>(
      builder: (context, state, child) {
        if (state.isRestoring) return const _RestorePage();
        if (state.session == null) return const _AdminSignInPage();
        return const _AdminShell();
      },
    );
  }
}

ThemeData _adminTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: _accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: _accent,
    onPrimary: Colors.white,
    surface: _surface,
    onSurface: const Color(0xFFF6F6F6),
    outline: _outline,
    error: const Color(0xFFFF6B6B),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: _page,
    fontFamily: 'Figtree',
    textTheme: ThemeData.dark().textTheme.apply(
          fontFamily: 'Figtree',
          bodyColor: const Color(0xFFF6F6F6),
          displayColor: const Color(0xFFF6F6F6),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _page,
      foregroundColor: Color(0xFFF6F6F6),
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: _surface,
      elevation: 0,
      // Keep independent sections visually separated when cards are stacked.
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: _outline),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      minVerticalPadding: 8,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    ),
    dividerColor: _outline,
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: _surface,
      indicatorColor: Color(0x33FF0000),
    ),
  );
}

class _RestorePage extends StatelessWidget {
  const _RestorePage();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: _accent),
        ),
      );
}

class _AdminSignInPage extends StatefulWidget {
  const _AdminSignInPage();

  @override
  State<_AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends State<_AdminSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _otp = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit(AdminAppController state) async {
    if (state.challengeId == null) {
      await state.beginLogin(email: _email.text, password: _password.text);
    } else {
      await state.verifyMfa(_otp.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final mfa = state.challengeId != null;
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width > 600 ? 430 : 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _BrandHeader(),
                  const SizedBox(height: 34),
                  Text(
                    adminText(context, 'منطقة وصول مقيّدة', 'Restricted access'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    adminText(
                      context,
                      'استخدم بيانات حساب RAVEN23 نفسها أو حساب Google المرتبط به. يجب منح الحساب صلاحية ADMIN مسبقًا.',
                      'Use your existing RAVEN23 credentials or its linked Google account. ADMIN access must already be granted to that account.',
                    ),
                    style: const TextStyle(color: _muted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  if (!state.backendConfigured)
                    _Notice(
                      text: adminText(
                        context,
                        'واجهة الإدارة غير مهيأة. لن يتم السماح بالدخول دون عنوان خادم صالح.',
                        'The admin API is not configured. Sign-in is disabled until a valid server URL is provided.',
                      ),
                    ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _Notice(text: state.errorMessage!, danger: true),
                  ],
                  if (!mfa) ...[
                    TextField(
                      controller: _email,
                      enabled: !state.isBusy && state.backendConfigured,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: adminText(
                          context,
                          'بريد حساب RAVEN23',
                          'RAVEN23 account email',
                        ),
                        prefixIcon: const Icon(Icons.alternate_email),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _password,
                      enabled: !state.isBusy && state.backendConfigured,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: adminText(context, 'كلمة المرور', 'Password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                      ),
                      onSubmitted: (_) => _submit(state),
                    ),
                  ] else ...[
                    Text(
                      adminText(context, 'تحقق إضافي مطلوب', 'Additional verification required'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      adminText(
                        context,
                        'أضف مفتاح الإعداد التالي إلى تطبيق Authenticator لديك، ثم أدخل الرمز المكوّن من 6 أرقام. احتفظ بالمفتاح سرًا.',
                        'Add the setup key below to your authenticator app, then enter its six-digit code. Keep this key private.',
                      ),
                      style: const TextStyle(color: _muted, height: 1.5),
                    ),
                    if (state.mfaSetupSecret != null) ...[
                      const SizedBox(height: 16),
                      SelectableText(
                        state.mfaSetupSecret!,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        adminText(
                          context,
                          'هذه خطوة الإعداد الأولى فقط. لا تغلق الصفحة قبل إضافة المفتاح إلى تطبيق المصادقة.',
                          'This is a one-time enrollment key. Add it to your authenticator before leaving this screen.',
                        ),
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _otp,
                      enabled: !state.isBusy,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: adminText(context, 'رمز التحقق', 'Verification code'),
                        prefixIcon: const Icon(Icons.verified_user_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: state.isBusy || !state.backendConfigured
                        ? null
                        : () => _submit(state),
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: state.isBusy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            mfa
                                ? adminText(context, 'تحقق ودخول', 'Verify and sign in')
                                : adminText(context, 'تسجيل الدخول', 'Sign in'),
                          ),
                  ),
                  if (!mfa) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: state.isBusy || !state.backendConfigured
                          ? null
                          : state.beginGoogleLogin,
                      icon: const Icon(Icons.account_circle_outlined),
                      label: Text(
                        adminText(context, 'المتابعة باستخدام Google', 'Continue with Google'),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        side: const BorderSide(color: _outline),
                      ),
                    ),
                  ],
                  if (mfa)
                    TextButton(
                      onPressed: state.isBusy
                          ? null
                          : () {
                              state.cancelMfa();
                              _otp.clear();
                            },
                      child: Text(adminText(context, 'إلغاء المحاولة', 'Cancel attempt')),
                    ),
                  const SizedBox(height: 22),
                  const Divider(),
                  const SizedBox(height: 16),
                  Text(
                    adminText(
                      context,
                      'لا يوجد تسجيل عام. سجّل بحساب RAVEN23 نفسه، ويجب أن يكون المالك قد منح هذا الحساب صلاحية ADMIN.',
                      'There is no public registration. Sign in with the same RAVEN23 account after its owner grants ADMIN access.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: state.toggleLocale,
                      icon: const Icon(Icons.language, size: 18),
                      label: Text(adminText(context, 'English', 'العربية')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _outline),
            ),
            child: SvgPicture.asset(
              'assets/images/raven23_mark.svg',
              width: 48,
              height: 48,
              colorFilter: const ColorFilter.mode(_accent, BlendMode.srcIn),
              semanticsLabel: 'RAVEN23',
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'RAVEN23',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 24,
              letterSpacing: 2,
            ),
          ),
          const Text(
            'ADMIN CONSOLE',
            style: TextStyle(
              color: _accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.4,
            ),
          ),
        ],
      );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: danger ? const Color(0x22FF6B6B) : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: danger ? const Color(0x66FF6B6B) : _outline,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: danger ? const Color(0xFFFFA0A0) : _muted,
            height: 1.45,
          ),
        ),
      );
}

class _AdminDestination {
  const _AdminDestination({
    required this.titleAr,
    required this.titleEn,
    required this.endpoint,
    required this.permission,
    required this.icon,
  });

  final String titleAr;
  final String titleEn;
  final String endpoint;
  final String permission;
  final IconData icon;
}

class _AdminShell extends StatefulWidget {
  const _AdminShell();

  @override
  State<_AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<_AdminShell> {
  int _selectedIndex = 0;

  static const _destinations = <_AdminDestination>[
    _AdminDestination(
      titleAr: 'نظرة عامة',
      titleEn: 'Overview',
      endpoint: 'admin/overview',
      permission: 'dashboard.read',
      icon: Icons.dashboard_outlined,
    ),
    _AdminDestination(
      titleAr: 'المستخدمون',
      titleEn: 'Users',
      endpoint: 'admin/users',
      permission: 'users.read',
      icon: Icons.people_outline,
    ),
    _AdminDestination(
      titleAr: 'الإشعارات',
      titleEn: 'Notifications',
      endpoint: 'admin/notifications',
      permission: 'notifications.read',
      icon: Icons.notifications_none,
    ),
    _AdminDestination(
      titleAr: 'الأجهزة',
      titleEn: 'Devices',
      endpoint: 'admin/devices',
      permission: 'devices.read',
      icon: Icons.devices_other,
    ),
    _AdminDestination(
      titleAr: 'الإصدارات',
      titleEn: 'Releases',
      endpoint: 'admin/releases',
      permission: 'releases.read',
      icon: Icons.system_update_alt,
    ),
    _AdminDestination(
      titleAr: 'إعدادات النظام',
      titleEn: 'Runtime settings',
      endpoint: 'admin/runtime-config',
      permission: 'config.read',
      icon: Icons.tune,
    ),
    _AdminDestination(
      titleAr: 'إعدادات التطبيق',
      titleEn: 'App configuration',
      endpoint: 'admin/app-config',
      permission: 'config.read',
      icon: Icons.settings_applications_outlined,
    ),
    _AdminDestination(
      titleAr: 'المشرفون',
      titleEn: 'Administrators',
      endpoint: 'admin/administrators',
      permission: 'admins.read',
      icon: Icons.admin_panel_settings_outlined,
    ),
    _AdminDestination(
      titleAr: 'سجل العمليات',
      titleEn: 'Audit log',
      endpoint: 'admin/audit-logs',
      permission: 'audit.read',
      icon: Icons.history,
    ),
    _AdminDestination(
      titleAr: 'الإعدادات',
      titleEn: 'Settings',
      endpoint: 'local/settings',
      permission: 'local.settings',
      icon: Icons.settings_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    // Keep the three primary mobile destinations present for every
    // administrator. Sections without a grant render an access-denied state;
    // their requests are still blocked by the client and server.
    const primaryEndpoints = {
      'admin/overview',
      'admin/users',
      'admin/notifications',
    };
    final visible = _destinations
        .where((item) =>
            item.endpoint == 'local/settings' ||
            primaryEndpoints.contains(item.endpoint) ||
            state.can(item.permission))
        .toList();

    if (visible.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('RAVEN23 ADMIN')),
        body: Center(
          child: Text(
            adminText(
              context,
              'لا توجد صلاحيات إدارية مرتبطة بهذا الحساب.',
              'No administrative permissions are assigned to this account.',
            ),
          ),
        ),
      );
    }

    final index =
        _selectedIndex >= visible.length ? visible.length - 1 : _selectedIndex;
    final selected = visible[index];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final primary = visible.where((item) => const {
          'admin/overview',
          'admin/users',
          'admin/notifications',
          'admin/releases',
          'admin/runtime-config',
        }.contains(item.endpoint)).toList();
    final mobileIndex =
        primary.indexWhere((item) => item.endpoint == selected.endpoint);

    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              width: 304,
              backgroundColor: _page,
              child: SafeArea(
                child: _AdminNavigationPanel(
                  destinations: visible,
                  session: state.session,
                  selectedEndpoint: selected.endpoint,
                  onDestinationSelected: (destination) {
                    final destinationIndex = visible.indexOf(destination);
                    if (destinationIndex >= 0) {
                      setState(() => _selectedIndex = destinationIndex);
                    }
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ),
      appBar: AppBar(
        leading: wide
            ? null
            : Builder(
                builder: (drawerContext) => IconButton(
                  tooltip: adminText(context, 'القائمة الجانبية', 'Open navigation'),
                  onPressed: () => Scaffold.of(drawerContext).openDrawer(),
                  icon: const Icon(Icons.menu_rounded),
                ),
              ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'R23',
                style: TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'RAVEN23 ADMIN',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: adminText(context, 'الإعدادات', 'Settings'),
            onPressed: () {
              final settingsIndex =
                  visible.indexWhere((item) => item.endpoint == 'local/settings');
              if (settingsIndex >= 0) {
                setState(() => _selectedIndex = settingsIndex);
              }
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 276,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: _surface,
                  border: BorderDirectional(
                    end: BorderSide(color: _outline),
                  ),
                ),
                child: SafeArea(
                  child: _AdminNavigationPanel(
                    destinations: visible,
                    session: state.session,
                    selectedEndpoint: selected.endpoint,
                    onDestinationSelected: (destination) {
                      final destinationIndex = visible.indexOf(destination);
                      if (destinationIndex >= 0) {
                        setState(() => _selectedIndex = destinationIndex);
                      }
                    },
                  ),
                ),
              ),
            ),
          Expanded(
            child: selected.endpoint == 'local/settings'
                ? const _AdminSettingsPage()
                : _AdminResourcePage(
                    key: ValueKey(selected.endpoint),
                    title: _label(context, selected),
                    endpoint: selected.endpoint,
                    permission: selected.permission,
                    isOverview: selected.endpoint == 'admin/overview',
                  ),
          ),
        ],
      ),
      bottomNavigationBar: wide || primary.isEmpty
          ? null
          : NavigationBar(
              selectedIndex: mobileIndex.clamp(0, primary.length - 1),
              onDestinationSelected: (value) {
                final destinationIndex = visible.indexOf(primary[value]);
                if (destinationIndex >= 0) {
                  setState(() => _selectedIndex = destinationIndex);
                }
              },
              destinations: [
                for (final item in primary)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.icon, color: _accent),
                    label: _label(context, item),
                  ),
              ],
            ),
    );
  }

  String _label(BuildContext context, _AdminDestination item) =>
      adminText(context, item.titleAr, item.titleEn);
}



class _AdminNavigationPanel extends StatelessWidget {
  const _AdminNavigationPanel({
    required this.destinations,
    required this.session,
    required this.selectedEndpoint,
    required this.onDestinationSelected,
  });

  final List<_AdminDestination> destinations;
  final AdminSession? session;
  final String selectedEndpoint;
  final ValueChanged<_AdminDestination> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0x22FF0000),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x66FF0000)),
                    ),
                    child: const Text(
                      'R23',
                      style: TextStyle(
                        color: _accent,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'RAVEN23',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          adminText(context, 'لوحة الإدارة', 'ADMIN CONTROL PANEL'),
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _raised,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _outline),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 21,
                      backgroundColor: Color(0x22FF0000),
                      child: Icon(
                        Icons.admin_panel_settings_outlined,
                        color: _accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session?.displayName.isNotEmpty == true
                                ? session!.displayName
                                : adminText(context, 'مشرف', 'Administrator'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            session?.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (session?.role ?? 'administrator').toUpperCase(),
                            style: const TextStyle(
                              color: _accent,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 2, 18, 10),
          child: Row(
            children: [
              Text(
                adminText(context, 'التنقل', 'NAVIGATION'),
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: Divider(color: _outline, height: 1)),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 14),
            children: [
              for (final destination in destinations)
                _destinationTile(context, destination),
            ],
          ),
        ),
        const Divider(height: 1, color: _outline),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 18),
          child: Row(
            children: [
              const Icon(Icons.lock_outline_rounded, color: _muted, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  adminText(
                    context,
                    'جلسة إدارة محمية',
                    'PROTECTED ADMIN SESSION',
                  ),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.55,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Color(0xFF36C982),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _destinationTile(
    BuildContext context,
    _AdminDestination destination,
  ) {
    final selected = destination.endpoint == selectedEndpoint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? const Color(0x22FF0000) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onDestinationSelected(destination),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? const Color(0x66FF0000) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  destination.icon,
                  size: 21,
                  color: selected ? _accent : _muted,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    adminText(
                      context,
                      destination.titleAr,
                      destination.titleEn,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFFE0E0E0),
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 6,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminSettingsPage extends StatelessWidget {
  const _AdminSettingsPage();

  Future<void> _confirmLogout(BuildContext context, AdminAppController state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout, color: _accent),
        title: Text(adminText(dialogContext, 'تسجيل الخروج من لوحة الإدارة؟', 'Sign out of ADMIN?')),
        content: Text(adminText(
          dialogContext,
          'سيتم إنهاء جلسة الإدارة الحالية وإزالة رمز الجلسة المحفوظ من هذا الجهاز. لن يتأثر حساب RAVEN23 الأساسي.',
          'This ends the administrator session and removes its saved token from this device. Your main RAVEN23 account is not affected.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'البقاء', 'Stay signed in')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تسجيل الخروج', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await state.logout();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final session = state.session;
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = constraints.maxWidth >= 700 ? 22.0 : 12.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(margin, 14, margin, 24),
          children: [
            Text(adminText(context, 'الإعدادات', 'Settings'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(adminText(context, 'إدارة تفضيلات التطبيق والجلسة الإدارية.', 'Manage app preferences and your administrator session.'),
                style: const TextStyle(color: _muted)),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(radius: 25, backgroundColor: _raised,
                        child: Icon(Icons.admin_panel_settings_outlined, color: _accent)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(session?.displayName ?? 'Administrator',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 8),
                          Text(session?.email ?? '', style: const TextStyle(color: _muted)),
                          const SizedBox(height: 8),
                          Text(session?.role.toUpperCase() ?? '',
                              style: const TextStyle(color: _accent, fontWeight: FontWeight.w800, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.language, color: _accent),
                    title: Text(adminText(context, 'لغة التطبيق', 'App language')),
                    subtitle: Text(state.locale.languageCode == 'ar' ? 'العربية' : 'English'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: state.isBusy ? null : state.toggleLocale,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined, color: _accent),
                    title: Text(adminText(context, 'نوع الجلسة', 'Session type')),
                    subtitle: Text(adminText(context,
                      'جلسة إدارة مستقلة عن جلسة تطبيق RAVEN23 الأساسية.',
                      'An administrator session separate from the main RAVEN23 app session.',
                    )),
                  ),
                ],
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(adminText(context, 'حول RAVEN23 ADMIN', 'About RAVEN23 ADMIN'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    const Text('RAVEN23 ADMIN',
                        style: TextStyle(color: _accent, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(adminText(context,
                      'واجهة إدارة خاصة. لا يوجد تسجيل عام، وكل العمليات الحساسة يعاد التحقق من صلاحياتها في الخادم.',
                      'Private administration client. Public registration is disabled and sensitive actions are authorized by the server.',
                    ), style: const TextStyle(color: _muted, height: 1.45)),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFFF7777)),
                title: Text(adminText(context, 'تسجيل الخروج', 'Sign out')),
                subtitle: Text(adminText(context,
                  'سيظهر تأكيد قبل إنهاء جلسة الإدارة.',
                  'A confirmation is required before ending the admin session.',
                )),
                trailing: const Icon(Icons.chevron_right),
                onTap: state.isBusy ? null : () => _confirmLogout(context, state),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AdminResourcePage extends StatefulWidget {
  const _AdminResourcePage({
    required this.title,
    required this.endpoint,
    required this.permission,
    this.isOverview = false,
    super.key,
  });

  final String title;
  final String endpoint;
  final String permission;
  final bool isOverview;

  @override
  State<_AdminResourcePage> createState() => _AdminResourcePageState();
}

class _AdminResourcePageState extends State<_AdminResourcePage> {
  late Future<dynamic> _future;
  final TextEditingController _administratorEmail = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _releaseVersion = TextEditingController();
  final TextEditingController _releaseBuild = TextEditingController();
  final TextEditingController _releaseMinimumBuild = TextEditingController();
  final TextEditingController _releaseGraceHours = TextEditingController(text: '168');
  final TextEditingController _releaseUrl = TextEditingController();
  final TextEditingController _releaseNotes = TextEditingController();
  final Set<String> _administratorPermissions = {'dashboard.read'};
  String _searchQuery = '';
  String _userStatusFilter = 'all';
  int _userPage = 1;
  bool _grantingAdministrator = false;
  bool _creatingRelease = false;
  bool _forceUpdate = false;
  String _releasePlatform = 'android';

  static const _grantablePermissions = <String>[
    'dashboard.read',
    'users.read',
    'users.suspend',
    'users.restore',
    'users.sessions.revoke',
    'users.subscription.manage',
    'users.warn',
    'users.delete',
    'devices.read',
    'devices.block',
    'devices.restore',
    'devices.delete',
    'notifications.read',
    'notifications.publish',
    'notifications.push',
    'notifications.delete',
    'releases.read',
    'releases.publish',
    'releases.block',
    'releases.restore',
    'releases.delete',
    'config.read',
    'config.write',
    'config.publish',
    'system.maintenance',
    'admins.read',
    'admins.invite',
    'admins.update_permissions',
    'admins.revoke',
    'audit.read',
  ];

  @override
  void dispose() {
    _administratorEmail.dispose();
    _searchController.dispose();
    _releaseVersion.dispose();
    _releaseBuild.dispose();
    _releaseMinimumBuild.dispose();
    _releaseGraceHours.dispose();
    _releaseUrl.dispose();
    _releaseNotes.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<dynamic> _load() {
    final query = <String, dynamic>{
      if (_searchQuery.isNotEmpty &&
          (widget.endpoint == 'admin/users' || widget.endpoint == 'admin/audit-logs'))
        'q': _searchQuery,
      if (widget.endpoint == 'admin/users') 'per_page': 25,
      if (widget.endpoint == 'admin/users') 'page': _userPage,
      if (widget.endpoint == 'admin/users') 'status': _userStatusFilter,
    };
    return context.read<AdminAppController>().loadResource(
          widget.endpoint,
          permission: widget.permission,
          query: query.isEmpty ? null : query,
        );
  }

  void _applySearch() {
    setState(() {
      _searchQuery = _searchController.text.trim();
      _userPage = 1;
      _future = _load();
    });
  }

  Future<void> _refresh() async {
    final refreshFuture = _load();
    setState(() {
      _future = refreshFuture;
    });
    try {
      await refreshFuture;
    } catch (_) {
      // The FutureBuilder renders the error state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final allowed = state.can(widget.permission);
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = constraints.maxWidth >= 700 ? 28.0 : 16.0;
        return RefreshIndicator(
          onRefresh: _refresh,
          color: _accent,
          child: ListView(
            key: const ValueKey('admin-resource-page-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(margin, 22, margin, 36),
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.isOverview
                    ? adminText(context, 'حالة منظومة RAVEN23', 'RAVEN23 system overview')
                    : adminText(context, 'بيانات مباشرة من واجهة الإدارة', 'Live data from the admin API'),
                style: const TextStyle(color: _muted),
              ),
              const SizedBox(height: 20),
              if (widget.endpoint == 'admin/users' ||
                  widget.endpoint == 'admin/audit-logs')
                _searchCard(context),
              if (widget.endpoint == 'admin/administrators' &&
                  state.can('admins.invite'))
                _administratorGrantCard(context, state),
              if (widget.endpoint == 'admin/releases' &&
                  state.can('releases.publish'))
                _releaseDraftCard(context, state),
              if (widget.endpoint == 'admin/notifications' &&
                  state.can('notifications.publish'))
                _AnnouncementComposer(
                  controller: state,
                  onPublished: _refresh,
                ),
              if (!allowed)
                _EmptyState(
                  icon: Icons.lock_outline,
                  title: adminText(context, 'الوصول غير مصرح', 'Access not granted'),
                  detail: adminText(
                    context,
                    'لا يمتلك حساب الإدارة الصلاحية المطلوبة لهذا القسم.',
                    'This administrator does not have permission to view this section.',
                  ),
                )
              else
                FutureBuilder<dynamic>(
                  key: ObjectKey(_future),
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(
                          child: CircularProgressIndicator(color: _accent),
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      final error = snapshot.error;
                      final missing = error is AdminApiException &&
                          (error.statusCode == 404 || error.statusCode == 501);
                      return _EmptyState(
                        icon: missing
                            ? Icons.construction_outlined
                            : Icons.cloud_off_outlined,
                        title: missing
                            ? adminText(context, 'واجهة الإدارة غير جاهزة', 'Admin API not ready')
                            : adminText(context, 'تعذر تحميل البيانات', 'Could not load data'),
                        detail: missing
                            ? adminText(
                                context,
                                'هذا القسم يحتاج إلى تنفيذ واجهة الإدارة المقابلة في الباك إند. لا يتم عرض بيانات تجريبية.',
                                'The matching backend endpoint has not been implemented. No sample data is shown.',
                              )
                            : error.toString(),
                      );
                    }
                    return _renderData(snapshot.data);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchCard(BuildContext context) {
    final label = widget.endpoint == 'admin/users'
        ? adminText(context, 'ابحث بالاسم أو البريد أو اسم المستخدم', 'Search name, email or username')
        : adminText(context, 'ابحث بنوع العملية أو البريد', 'Search event or email');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textDirection: TextDirection.ltr,
                    onSubmitted: (_) => _applySearch(),
                    decoration: InputDecoration(
                      hintText: label,
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: adminText(context, 'بحث', 'Search'),
                  onPressed: _applySearch,
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
            if (widget.endpoint == 'admin/users') ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _userStatusFilter,
                decoration: InputDecoration(
                  labelText: adminText(context, 'تصفية الحسابات', 'Filter accounts'),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(adminText(context, 'كل الحسابات', 'All accounts'))),
                  DropdownMenuItem(value: 'active', child: Text(adminText(context, 'نشطة', 'Active'))),
                  DropdownMenuItem(value: 'suspended', child: Text(adminText(context, 'معلّقة', 'Suspended'))),
                  DropdownMenuItem(value: 'verified', child: Text(adminText(context, 'موثقة', 'Verified'))),
                  DropdownMenuItem(value: 'unverified', child: Text(adminText(context, 'غير موثقة', 'Unverified'))),
                  DropdownMenuItem(value: 'guest', child: Text(adminText(context, 'ضيوف', 'Guests'))),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _userStatusFilter = value;
                    _userPage = 1;
                    _future = _load();
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _releaseDraftCard(BuildContext context, AdminAppController state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(
                context,
                _releasePlatform == 'android_tv'
                    ? 'إضافة إصدار Android TV'
                    : 'إضافة إصدار Android',
                _releasePlatform == 'android_tv'
                    ? 'Add Android TV release'
                    : 'Add Android release',
              ),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'يُحفظ الإصدار كمسودة أولًا. النشر والحظر والاستعادة إجراءات منفصلة ومدققة.',
                'A release is saved as a draft first. Publish, block and restore are separate audited actions.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _releasePlatform,
              decoration: InputDecoration(
                labelText: adminText(context, 'المنصة', 'Platform'),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'android',
                  child: Text('Android'),
                ),
                DropdownMenuItem(
                  value: 'android_tv',
                  child: Text('Android TV'),
                ),
              ],
              onChanged: _creatingRelease
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _releasePlatform = value);
                      }
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseVersion,
              enabled: !_creatingRelease,
              decoration: InputDecoration(
                labelText: adminText(context, 'رقم الإصدار', 'Version'),
                hintText: '1.0.0',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseBuild,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'رقم البناء', 'Build number'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseMinimumBuild,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'أقل بناء مدعوم (اختياري)', 'Minimum supported build (optional)'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseGraceHours,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'مهلة التحديث الإجباري بالساعات', 'Grace period before mandatory update (hours)'),
                helperText: adminText(context, '168 = سبعة أيام، 72 = ثلاثة أيام، 0 = فوري عند النشر.', '168 = 7 days, 72 = 3 days, 0 = immediate on publish.'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseUrl,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: adminText(context, 'رابط APK آمن HTTPS', 'HTTPS APK download URL'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseNotes,
              enabled: !_creatingRelease,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: adminText(context, 'ملاحظات الإصدار', 'Release notes'),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _forceUpdate,
              onChanged: _creatingRelease
                  ? null
                  : (value) => setState(() => _forceUpdate = value ?? false),
              title: Text(
                adminText(context, 'يتطلب تحديثًا إجباريًا', 'Mark as a mandatory update'),
              ),
            ),
            FilledButton.icon(
              onPressed: _creatingRelease ? null : () => _submitRelease(context, state),
              icon: _creatingRelease
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.add),
              label: Text(adminText(context, 'حفظ كمسودة', 'Save draft')),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitRelease(
    BuildContext context,
    AdminAppController state,
  ) async {
    final buildNumber = int.tryParse(_releaseBuild.text.trim());
    final minimumText = _releaseMinimumBuild.text.trim();
    final minimumBuild = minimumText.isEmpty ? null : int.tryParse(minimumText);
    final graceText = _releaseGraceHours.text.trim();
    final graceHours = graceText.isEmpty ? 168 : int.tryParse(graceText);
    final downloadUri = Uri.tryParse(_releaseUrl.text.trim());
    final secureDownloadUrl = downloadUri != null &&
        downloadUri.scheme == 'https' &&
        downloadUri.host.isNotEmpty &&
        downloadUri.userInfo.isEmpty;
    if (_releaseVersion.text.trim().isEmpty ||
        buildNumber == null ||
        buildNumber < 1 ||
        (minimumText.isNotEmpty &&
            (minimumBuild == null || minimumBuild < 1 || minimumBuild > buildNumber)) ||
        graceHours == null ||
        graceHours < 0 ||
        graceHours > 2160 ||
        !secureDownloadUrl) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminText(
              context,
              'أدخل رقم إصدار ورقم بناء صحيحًا ورابط HTTPS.',
              'Enter a version, valid build number and HTTPS download URL.',
            ),
          ),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(
      context,
      'حُفظ الإصدار كمسودة.',
      'Release saved as a draft.',
    );
    setState(() => _creatingRelease = true);
    try {
      await state.createRelease(
        platform: _releasePlatform,
        version: _releaseVersion.text,
        buildNumber: buildNumber,
        minimumSupportedBuild: minimumBuild,
        gracePeriodHours: graceHours,
        downloadUrl: _releaseUrl.text,
        releaseNotes: _releaseNotes.text,
        forceUpdate: _forceUpdate,
      );
      _releaseVersion.clear();
      _releaseBuild.clear();
      _releaseMinimumBuild.clear();
      _releaseGraceHours.text = '168';
      _releasePlatform = 'android';
      _releaseUrl.clear();
      _releaseNotes.clear();
      _forceUpdate = false;
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      await _refresh();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _creatingRelease = false);
    }
  }

  Widget _recordCard(BuildContext context, Map<dynamic, dynamic> item) {
    Widget? trailing;
    final controller = context.read<AdminAppController>();
    assert(() {
      if (widget.endpoint == 'admin/releases' ||
          widget.endpoint == 'admin/administrators') {
        debugPrint(
          'ADMIN_CARD endpoint=${widget.endpoint} id=${item['id']} '
          'status=${item['status']} role=${item['role']} '
          'publish=${controller.can('releases.publish')} '
          'editPermissions=${controller.can('admins.update_permissions')} '
          'revoke=${controller.can('admins.revoke')}',
        );
      }
      return true;
    }());
    if (widget.endpoint == 'admin/administrators') {
      final membershipId = item['id']?.toString() ?? '';
      final isDelegatedMembership = membershipId.isNotEmpty &&
          item['role']?.toString() != 'owner' &&
          membershipId != controller.session?.id;
      final actions = <Widget>[
        if (isDelegatedMembership &&
            controller.can('admins.update_permissions'))
          IconButton(
            tooltip: adminText(context, 'تعديل الصلاحيات', 'Edit permissions'),
            onPressed: () => _editAdministratorPermissions(context, item),
            icon: const Icon(Icons.tune),
          ),
        if (isDelegatedMembership && controller.can('admins.revoke'))
          IconButton(
            tooltip: adminText(context, 'إلغاء الصلاحية', 'Revoke access'),
            onPressed: () => _confirmRevokeAdministrator(context, item),
            icon: const Icon(Icons.person_remove_alt_1_outlined),
          ),
      ];
      if (actions.isNotEmpty) {
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: actions,
        );
      }
    } else if (widget.endpoint == 'admin/devices') {
      final deviceId = item['device_id']?.toString() ?? '';
      final blocked = item['access_status']?.toString() == 'blocked';
      final canBlock = controller.can('devices.block');
      final canRestore = controller.can('devices.restore');
      final canDelete = controller.can('devices.delete');
      final deviceActions = <Widget>[
        if (deviceId.isNotEmpty && blocked && canRestore)
          IconButton(
            tooltip: adminText(context, 'فك حظر الجهاز', 'Restore device'),
            onPressed: () => _changeDeviceAccess(item, 'restore'),
            icon: const Icon(Icons.lock_open_outlined),
          ),
        if (deviceId.isNotEmpty && !blocked && canBlock)
          IconButton(
            tooltip: adminText(context, 'حظر الجهاز', 'Block device'),
            onPressed: () => _changeDeviceAccess(item, 'block'),
            icon: const Icon(Icons.block_outlined, color: Color(0xFFFF7777)),
          ),
        if (deviceId.isNotEmpty && canDelete)
          IconButton(
            tooltip: blocked
                ? adminText(context, 'فك الحظر قبل الحذف', 'Restore before delete')
                : adminText(context, 'حذف الجهاز', 'Delete device'),
            onPressed: blocked ? null : () => _confirmDeleteDevice(item),
            icon: const Icon(Icons.delete_outline, color: Color(0xFFFF7777)),
          ),
      ];
      if (deviceActions.isNotEmpty) {
        trailing = Row(mainAxisSize: MainAxisSize.min, children: deviceActions);
      }
    } else if (widget.endpoint == 'admin/releases') {
      final canEdit = controller.can('releases.publish');
      final canDelete = controller.can('releases.delete');
      final editButton = canEdit
          ? IconButton(
              tooltip: adminText(context, 'تعديل الإصدار', 'Edit release'),
              onPressed: () => _editRelease(context, item),
              icon: const Icon(Icons.edit_outlined),
            )
          : null;
      final statusButton = _releaseActionButton(context, item, controller);
      final deleteButton = canDelete
          ? IconButton(
              tooltip: adminText(context, 'حذف الإصدار', 'Delete release'),
              onPressed: () => _confirmDeleteRelease(context, item, controller),
              icon: const Icon(Icons.delete_outline, color: Color(0xFFFF7777)),
            )
          : null;
      assert(() {
        debugPrint(
          'ADMIN_RELEASE_ACTION page=${identityHashCode(this)} '
          'id=${item['id']} status=${item['status']} '
          'canEdit=$canEdit canDelete=$canDelete '
          'editButton=${editButton != null} '
          'statusButton=${statusButton != null} '
          'deleteButton=${deleteButton != null}',
        );
        return true;
      }());
      final actions = [
        if (editButton != null) editButton,
        if (statusButton != null) statusButton,
        if (deleteButton != null) deleteButton,
      ];
      trailing = actions.isEmpty
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: actions);
    }

    final deviceName = item['device_name']?.toString().trim() ?? '';
    final deviceIdentifier = item['device_id']?.toString() ?? '';
    final deviceStatus = item['access_status']?.toString() == 'blocked'
        ? adminText(context, 'محظور', 'Blocked')
        : adminText(context, 'نشط', 'Active');
    final devicePlatform = item['platform']?.toString() ?? '';
    final stableIdentityAvailable = item['stable_identity_available'] == true;
    final deviceIdentityStatus = stableIdentityAvailable
        ? adminText(context, 'بصمة ثابتة', 'Stable identity')
        : adminText(context, 'UUID التثبيت فقط', 'Install UUID only');
    final linkedAccounts = item['linked_accounts']?.toString() ?? '0';
    final installationCount = int.tryParse(item['installation_count']?.toString() ?? '') ?? 1;
    final lastSeen = item['last_seen_at']?.toString() ?? '';
    final title = widget.endpoint == 'admin/devices'
        ? '${deviceName.isNotEmpty ? deviceName : 'Device'} • $deviceIdentifier'
        : widget.endpoint == 'admin/users'
        ? (item['name']?.toString().isNotEmpty == true
            ? '${item['name']}  •  ${item['email'] ?? ''}'
            : _firstField(item, const ['email', 'id']))
        : widget.endpoint == 'admin/notifications'
            ? '${item['notification_type'] ?? 'Notification'}  •  ${item['user_email'] ?? ''}'
            : widget.endpoint == 'admin/audit-logs'
                ? '${item['event'] ?? 'Event'}  •  ${item['actor'] ?? ''}'
                : _firstField(item, const [
                    'display_name',
                    'name',
                    'title',
                    'email',
                    'version',
                    'event',
                    'id',
                  ]);
    final subtitle = widget.endpoint == 'admin/devices'
        ? '$deviceStatus • $devicePlatform • $deviceIdentityStatus • ${adminText(context, 'الحسابات المرتبطة', 'linked accounts')}: $linkedAccounts • ${adminText(context, 'التثبيتات', 'installations')}: $installationCount • $lastSeen'
        : widget.endpoint == 'admin/users'
        ? '${item['status'] ?? ''}  •  ${item['provider'] ?? ''}  •  ${adminText(context, 'الأجهزة', 'devices')}: ${item['devices_count'] ?? 0}'
        : widget.endpoint == 'admin/notifications'
            ? '${item['status'] ?? ''}  •  ${adminText(context, 'المحاولات', 'attempts')}: ${item['attempts'] ?? 0}  •  ${item['created_at'] ?? ''}'
            : widget.endpoint == 'admin/audit-logs'
                ? '${item['subject'] ?? ''}  •  ${item['created_at'] ?? ''}'
                : _firstField(item, const [
                    'status',
                    'role',
                    'platform',
                    'value',
                    'last_seen_at',
                    'created_at',
                    'build_number',
                    'channel',
                    'last_error_type',
                  ]);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: const CircleAvatar(
            backgroundColor: _raised,
            child: Icon(Icons.circle, size: 10, color: _accent),
          ),
          title: InkWell(
            onTap: () => widget.endpoint == 'admin/users'
                ? _showUserDetails(context, item)
                : _showRecordDetails(context, item),
            child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          subtitle: InkWell(
            onTap: () => widget.endpoint == 'admin/users'
                ? _showUserDetails(context, item)
                : _showRecordDetails(context, item),
            child: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
          ),
          trailing: trailing,
        ),
      ),
    );
  }

  Future<void> _showUserDetails(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    try {
      final raw = await controller.loadResource(
        'admin/users/$id',
        permission: 'users.read',
      );
      dynamic data = raw;
      if (data is Map && data['data'] is Map) data = data['data'];
      if (data is Map && context.mounted) {
        _showRecordDetails(context, Map<dynamic, dynamic>.from(data));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  void _showRecordDetails(BuildContext context, Map<dynamic, dynamic> item) {
    final details = <MapEntry<String, String>>[];
    void add(String key, String label) {
      final value = item[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        details.add(MapEntry(label, value.toString()));
      }
    }
    if (widget.endpoint == 'admin/users') {
      add('id', 'ID');
      add('name', adminText(context, 'الاسم', 'Name'));
      add('email', 'Email');
      add('username', 'Username');
      add('status', adminText(context, 'حالة الحساب', 'Account state'));
      add('account_status', adminText(context, 'حالة الوصول', 'Access status'));
      add('suspension_reason', adminText(context, 'سبب التعليق', 'Suspension reason'));
      add('suspended_at', adminText(context, 'تاريخ التعليق', 'Suspended at'));
      add('provider', adminText(context, 'طريقة الدخول', 'Sign-in provider'));
      add('is_guest', adminText(context, 'حساب ضيف', 'Guest account'));
      add('is_verified', adminText(context, 'حساب موثق', 'Verified account'));
      add('is_admin', adminText(context, 'عضوية إدارية', 'Administrator account'));
      add('admin_role', adminText(context, 'الدور الإداري', 'Administrator role'));
      add('joined_at', adminText(context, 'تاريخ الانضمام', 'Joined'));
      add('last_seen_at', adminText(context, 'آخر ظهور', 'Last seen'));
      add('devices_count', adminText(context, 'الأجهزة المسجلة', 'Registered devices'));
      add('push_subscriptions_count', adminText(context, 'اشتراكات الإشعارات', 'Push subscriptions'));
      final wallet = item['wallet'];
      if (wallet is Map) {
        details.add(MapEntry(
          adminText(context, 'المحفظة', 'Wallet'),
          wallet.entries.map((entry) => '${entry.key}: ${entry.value}').join('\n'),
        ));
      }
      final entitlements = item['entitlements'];
      if (entitlements is List && entitlements.isNotEmpty) {
        details.add(MapEntry(
          adminText(context, 'الاستحقاقات', 'Entitlements'),
          entitlements.map((entry) => entry is Map
              ? entry.entries.map((field) => '${field.key}: ${field.value}').join(', ')
              : entry.toString()).join('\n\n'),
        ));
      }
    } else if (widget.endpoint == 'admin/notifications') {
      add('id', 'ID');
      if (item['title'] != null) {
        add('title', adminText(context, 'عنوان الإعلان', 'Announcement title'));
        add('body', adminText(context, 'المحتوى', 'Message'));
        add('category', adminText(context, 'التصنيف', 'Category'));
        add('status', adminText(context, 'الحالة', 'Status'));
        add('target_user_name', adminText(context, 'اسم المستخدم المستهدف', 'Target user'));
        add('target_user_email', adminText(context, 'بريد المستخدم المستهدف', 'Target user email'));
        add('published_at', adminText(context, 'تاريخ النشر', 'Published at'));
      } else {
        add('notification_type', adminText(context, 'نوع الإشعار', 'Notification type'));
        add('status', adminText(context, 'الحالة', 'Status'));
        add('user_name', adminText(context, 'المستخدم', 'User'));
        add('user_email', 'Email');
        add('attempts', adminText(context, 'عدد المحاولات', 'Attempts'));
        add('available_at', adminText(context, 'متاح منذ', 'Available at'));
        add('last_dispatched_at', adminText(context, 'آخر محاولة إرسال', 'Last dispatched'));
        add('sent_at', adminText(context, 'تاريخ الإرسال', 'Sent at'));
        add('last_error_type', adminText(context, 'نوع الخطأ', 'Error type'));
        add('created_at', adminText(context, 'تاريخ الإنشاء', 'Created'));
      }
    } else if (widget.endpoint == 'admin/audit-logs') {
      add('id', 'ID');
      add('event', adminText(context, 'العملية', 'Event'));
      add('actor', adminText(context, 'المنفّذ', 'Actor'));
      add('subject', adminText(context, 'المتأثر', 'Subject'));
      add('created_at', adminText(context, 'التاريخ', 'Date'));
      final metadata = item['metadata'];
      if (metadata is Map && metadata.isNotEmpty) {
        details.add(MapEntry(
          adminText(context, 'بيانات إضافية', 'Metadata'),
          metadata.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
        ));
      }
    } else if (widget.endpoint == 'admin/releases') {
      add('id', 'ID');
      add('platform', 'Platform');
      add('channel', 'Channel');
      add('version', 'Version');
      add('build_number', adminText(context, 'رقم البناء', 'Build number'));
      add('minimum_supported_build', adminText(context, 'أقل إصدار مدعوم', 'Minimum supported build'));
      add('status', adminText(context, 'الحالة', 'Status'));
      add('force_update', adminText(context, 'تحديث إجباري', 'Force update'));
      add('download_url', adminText(context, 'رابط التنزيل', 'Download URL'));
      add('release_notes', adminText(context, 'ملاحظات الإصدار', 'Release notes'));
      add('published_at', adminText(context, 'تاريخ النشر', 'Published at'));
    } else if (widget.endpoint == 'admin/administrators') {
      add('id', 'ID');
      add('display_name', adminText(context, 'الاسم', 'Name'));
      add('name', adminText(context, 'الاسم', 'Name'));
      add('email', 'Email');
      add('role', adminText(context, 'الدور', 'Role'));
      add('status', adminText(context, 'الحالة', 'Status'));
      final permissions = item['permissions'];
      if (permissions is List) {
        details.add(MapEntry(adminText(context, 'الصلاحيات', 'Permissions'), permissions.join(', ')));
      }
    } else {
      for (final entry in item.entries) {
        final value = entry.value;
        if (value != null && value is! Map && value is! List) {
          details.add(MapEntry(entry.key.toString(), value.toString()));
        }
      }
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                _firstField(item, const ['name', 'title', 'event', 'notification_type', 'version', 'email', 'id']),
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              for (final detail in details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(detail.key, style: const TextStyle(color: _muted, fontSize: 12)),
                      const SizedBox(height: 8),
                      SelectableText(detail.value, style: const TextStyle(height: 1.45)),
                    ],
                  ),
                ),
              if (widget.endpoint == 'admin/notifications')
                const _Notice(
                  text: 'Published announcements appear in the RAVEN23 in-app inbox. They do not send push notifications; external push delivery remains disabled until a provider is enabled.',
                ),
              if (widget.endpoint == 'admin/users')
                _UserActionPanel(
                  item: item,
                  controller: context.read<AdminAppController>(),
                  onChanged: _refresh,
                ),

            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editAdministratorPermissions(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final membershipId = item['id']?.toString() ?? '';
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(
      context,
      'تم تحديث الصلاحيات.',
      'Permissions updated.',
    );
    final raw = item['permissions'];
    final selected = raw is List ? raw.whereType<String>().toSet() : <String>{};
    selected.retainAll(_grantablePermissions.toSet());
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل صلاحيات المشرف', 'Edit administrator permissions')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final permission in _grantablePermissions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(permission),
                      title: Text(permission, style: const TextStyle(fontSize: 13)),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selected.add(permission);
                        } else {
                          selected.remove(permission);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: selected.isEmpty ? null : () => Navigator.of(dialogContext).pop(selected),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (result == null || membershipId.isEmpty || !navigator.mounted) return;
    try {
      await controller.updateAdministratorPermissions(
        membershipId: membershipId,
        permissions: result.toList(),
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget? _releaseActionButton(
    BuildContext context,
    Map<dynamic, dynamic> item,
    AdminAppController controller,
  ) {
    final status = item['status']?.toString();
    final id = item['id']?.toString() ?? '';
    String? action;
    String? tooltip;
    IconData? icon;
    if (status == 'draft' && controller.can('releases.publish')) {
      action = 'publish';
      tooltip = adminText(context, 'نشر الإصدار', 'Publish release');
      icon = Icons.publish;
    } else if (status == 'published' && controller.can('releases.block')) {
      action = 'block';
      tooltip = adminText(context, 'حظر الإصدار', 'Block release');
      icon = Icons.block;
    } else if (status == 'blocked' && controller.can('releases.restore')) {
      action = 'restore';
      tooltip = adminText(context, 'استعادة الإصدار', 'Restore release');
      icon = Icons.restore;
    }
    if (action == null || id.isEmpty || icon == null) return null;
    return IconButton(
      tooltip: tooltip,
      onPressed: () => _runReleaseAction(context, controller, id, action!),
      icon: Icon(icon),
    );
  }

  Future<void> _editRelease(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final currentStatus = item['status']?.toString() ?? 'draft';
    final isPublished = currentStatus == 'published';
    final successMessage = adminText(context, 'تم تحديث بيانات الإصدار.', 'Release updated.');
    final version = TextEditingController(text: item['version']?.toString() ?? '');
    final build = TextEditingController(text: item['build_number']?.toString() ?? '');
    final minimum = TextEditingController(text: item['minimum_supported_build']?.toString() ?? '');
    final graceHours = TextEditingController(text: (item['grace_period_hours'] ?? 168).toString());
    final url = TextEditingController(text: item['download_url']?.toString() ?? '');
    final notes = TextEditingController(text: item['release_notes']?.toString() ?? '');
    String platform = item['platform']?.toString() ?? 'android';
    String channel = item['channel']?.toString() ?? 'stable';
    bool forceUpdate = item['force_update'] == true;
    bool isValidDraft() {
      final buildNumber = int.tryParse(build.text.trim());
      final minimumBuild = minimum.text.trim().isEmpty
          ? null
          : int.tryParse(minimum.text.trim());
      final grace = int.tryParse(graceHours.text.trim());
      final uri = Uri.tryParse(url.text.trim());
      return version.text.trim().isNotEmpty &&
          grace != null && grace >= 0 && grace <= 2160 &&
          buildNumber != null &&
          buildNumber > 0 &&
          (minimum.text.trim().isEmpty ||
              (minimumBuild != null &&
                  minimumBuild > 0 &&
                  minimumBuild <= buildNumber)) &&
          uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty;
    }
    final result = await _showDialogAndWaitForTransition<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل الإصدار', 'Edit release')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isPublished)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x22F0B44D),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        adminText(
                          dialogContext,
                          'تنبيه: هذا الإصدار منشور ويؤثر في سياسة التحديث. سيُطبّق التعديل فور حفظه، مع الاحتفاظ بحالة النشر الحالية.',
                          'Warning: this release is published and affects update policy. Changes apply immediately while its published status is preserved.',
                        ),
                        style: const TextStyle(height: 1.4),
                      ),
                    ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: platform,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'المنصة', 'Platform')),
                    items: const [
                      DropdownMenuItem(value: 'android', child: Text('Android')),
                      DropdownMenuItem(value: 'android_tv', child: Text('Android TV')),
                    ],
                    onChanged: (value) => setDialogState(() => platform = value ?? 'android'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: channel,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'قناة الإصدار', 'Release channel')),
                    items: [
                      DropdownMenuItem(value: 'stable', child: Text(adminText(dialogContext, 'مستقر', 'Stable'))),
                      DropdownMenuItem(value: 'beta', child: Text('Beta')),
                    ],
                    onChanged: (value) => setDialogState(() => channel = value ?? 'stable'),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: version, onChanged: (_) => setDialogState(() {}), decoration: InputDecoration(labelText: adminText(dialogContext, 'رقم الإصدار', 'Version'))),
                  const SizedBox(height: 12),
                  TextField(controller: build, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'رقم البناء', 'Build number'))),
                  const SizedBox(height: 12),
                  TextField(controller: minimum, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'أقل بناء مدعوم (اختياري)', 'Minimum supported build (optional)'))),
                  const SizedBox(height: 12),
                  TextField(controller: graceHours, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'مهلة التحديث الإجباري بالساعات', 'Grace period before mandatory update (hours)'), helperText: '0–2160')),
                  const SizedBox(height: 12),
                  TextField(controller: url, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.url, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: adminText(dialogContext, 'رابط التنزيل HTTPS', 'HTTPS download URL'))),
                  const SizedBox(height: 12),
                  TextField(controller: notes, onChanged: (_) => setDialogState(() {}), minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: adminText(dialogContext, 'ملاحظات الإصدار', 'Release notes'))),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceUpdate,
                    onChanged: (value) => setDialogState(() => forceUpdate = value ?? false),
                    title: Text(adminText(dialogContext, 'تحديث إجباري', 'Mandatory update')),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: !isValidDraft()
                  ? null
                  : () {
                      final buildNumber = int.parse(build.text.trim());
                      final minimumBuild = minimum.text.trim().isEmpty
                          ? null
                          : int.parse(minimum.text.trim());
                      Navigator.of(dialogContext).pop({
                        'platform': platform,
                        'channel': channel,
                        'version': version.text.trim(),
                        'build_number': buildNumber,
                        'minimum_supported_build': minimumBuild,
                        'grace_period_hours': int.parse(graceHours.text.trim()),
                        'download_url': url.text.trim(),
                        'release_notes': notes.text,
                        'force_update': forceUpdate,
                      });
                    },
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ التعديلات', 'Save changes')),
            ),
          ],
        ),
      ),
    );
    version.dispose();
    build.dispose();
    minimum.dispose();
    graceHours.dispose();
    url.dispose();
    notes.dispose();
    if (result == null || !mounted) return;
    try {
      await controller.updateRelease(
        releaseId: id,
        platform: result['platform'] as String,
        channel: result['channel'] as String,
        version: result['version'] as String,
        buildNumber: result['build_number'] as int,
        minimumSupportedBuild: result['minimum_supported_build'] as int?,
        gracePeriodHours: result['grace_period_hours'] as int,
        downloadUrl: result['download_url'] as String,
        releaseNotes: result['release_notes'] as String,
        forceUpdate: result['force_update'] as bool,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _confirmDeleteRelease(
    BuildContext context,
    Map<dynamic, dynamic> item,
    AdminAppController controller,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final status = item['status']?.toString() ?? 'unknown';
    final version = item['version']?.toString() ?? id;
    final isPublished = status == 'published';
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'حذف الإصدار نهائياً؟', 'Permanently delete release?')),
        content: Text(adminText(
          dialogContext,
          isPublished
              ? 'الإصدار $version منشور حالياً. حذفه سيزيله من سياسة التحديث النشطة فوراً. سيُحفظ سجل تدقيق بالبيانات الأساسية للعملية. لا يمكن التراجع عن الحذف.'
              : 'سيُحذف الإصدار $version وحالته الحالية نهائياً. سيُحفظ سجل تدقيق بالبيانات الأساسية للعملية.',
          isPublished
              ? 'Release $version is currently published. Deleting it immediately removes it from active update policy. An audit snapshot of its key metadata is retained. This cannot be undone.'
              : 'Release $version and its current status will be permanently deleted. An audit snapshot of its key metadata is retained.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB83C3C)),
            child: Text(adminText(dialogContext, 'حذف نهائياً', 'Delete permanently')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.deleteRelease(id);
      if (!context.mounted || !messenger.mounted) return;
      await _refresh();
      if (!context.mounted || !messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم حذف الإصدار.', 'Release deleted.'))),
      );
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _runReleaseAction(
    BuildContext context,
    AdminAppController controller,
    String id,
    String action,
  ) async {
    final verb = switch (action) {
      'publish' => adminText(context, 'نشر', 'publish'),
      'block' => adminText(context, 'حظر', 'block'),
      _ => adminText(context, 'استعادة', 'restore'),
    };
    final successMessage = switch (action) {
      'publish' => adminText(context, 'تم نشر الإصدار.', 'Release published.'),
      'block' => adminText(context, 'تم حظر الإصدار.', 'Release blocked.'),
      _ => adminText(context, 'تمت استعادة الإصدار.', 'Release restored.'),
    };
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'تأكيد الإجراء', 'Confirm release action')),
        content: Text(adminText(
          dialogContext,
          'هل تريد بالتأكيد $verb هذا الإصدار؟ سيتم تسجيل الإجراء في سجل العمليات.',
          'Are you sure you want to $verb this release? The action will be recorded in the audit log.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تأكيد', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.updateReleaseStatus(id, action);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _administratorGrantCard(
    BuildContext context,
    AdminAppController state,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'منح صلاحية ADMIN لحساب موجود', 'Grant ADMIN access to an existing account'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'أدخل البريد الذي سجّل به المستخدم في RAVEN23. لن يتم إنشاء حساب أو كلمة مرور جديدة.',
                'Enter the email the user already uses in RAVEN23. No new account or password is created.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _administratorEmail,
              enabled: !_grantingAdministrator,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: adminText(context, 'بريد حساب RAVEN23', 'RAVEN23 account email'),
                prefixIcon: const Icon(Icons.alternate_email),
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                adminText(
                  context,
                  'الصلاحيات (${_administratorPermissions.length} محددة)',
                  'Permissions (${_administratorPermissions.length} selected)',
                ),
              ),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 10,
                     runSpacing: 8,
                    children: [
                      for (final permission in _grantablePermissions)
                        FilterChip(
                          label: Text(permission),
                          selected: _administratorPermissions.contains(permission),
                          onSelected: _grantingAdministrator
                              ? null
                              : (selected) {
                                  setState(() {
                                    if (selected) {
                                      _administratorPermissions.add(permission);
                                    } else {
                                      _administratorPermissions.remove(permission);
                                    }
                                  });
                                },
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _grantingAdministrator ||
                      _administratorEmail.text.trim().isEmpty ||
                      _administratorPermissions.isEmpty
                  ? null
                  : () => _grantAdministrator(context, state),
              icon: _grantingAdministrator
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.admin_panel_settings_outlined),
              label: Text(
                adminText(context, 'منح الصلاحيات', 'Grant permissions'),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _grantAdministrator(
    BuildContext context,
    AdminAppController state,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(
      context,
      'تم منح الصلاحيات للحساب الموجود.',
      'Administrator access was granted to the existing account.',
    );
    setState(() => _grantingAdministrator = true);
    try {
      await state.grantAdministrator(
        email: _administratorEmail.text,
        permissions: _administratorPermissions.toList(),
      );
      _administratorEmail.clear();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      await _refresh();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _grantingAdministrator = false);
    }
  }

  Widget _renderData(dynamic raw) {
    dynamic data = raw;
    if (data is Map && data['data'] != null) data = data['data'];

    final root = data is Map ? data : null;
    final announcements = root != null && root['announcements'] is List
        ? List<dynamic>.from(root['announcements'] as List)
        : <dynamic>[];
    assert(() {
      debugPrint(
        'ADMIN_RENDER endpoint=${widget.endpoint} page=${identityHashCode(this)} '
        'controller=${identityHashCode(context.read<AdminAppController>())} '
        'rawType=${raw.runtimeType} '
        'rawKeys=${raw is Map ? raw.keys.toList() : '-'} '
        'rootType=${root.runtimeType} '
        'rootKeys=${root?.keys.toList() ?? '-'} '
        'announcements=${announcements.length} '
        'summaryType=${root?['summary']?.runtimeType} '
        'itemsType=${root?['items']?.runtimeType}',
      );
      return true;
    }());
    final runtimeSettings = root != null && root['settings'] is Map
        ? Map<String, dynamic>.from(root['settings'] as Map)
        : null;
    final pagination = root != null && root['pagination'] is Map
        ? Map<dynamic, dynamic>.from(root['pagination'] as Map)
        : null;
    final notificationSummary = root != null && root['summary'] is Map
        ? root['summary'] as Map
        : const <dynamic, dynamic>{};
    final pushReady = root?['push_delivery_ready'] == true;
    final pushReadiness = root?['push_readiness'] is Map
        ? Map<String, dynamic>.from(root!['push_readiness'] as Map)
        : const <String, dynamic>{};
    final pushDispatchDriver =
        root?['push_dispatch_driver']?.toString() ?? 'database';
    final fcmSubscriptionCount = int.tryParse(
          notificationSummary['fcm_subscriptions']?.toString() ?? '',
        ) ??
        0;

    final metrics = root != null
        ? (root['metrics'] is Map
            ? root['metrics'] as Map
            : root['summary'] is Map
                ? root['summary'] as Map
                : null)
        : null;
    final metricEntries = metrics?.entries
            .where((entry) => entry.value is num)
            .toList() ??
        const [];
    final metricCards = metricEntries.isEmpty
        ? const <Widget>[]
        : <Widget>[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final entry in metricEntries)
                  SizedBox(
                    width: ((MediaQuery.sizeOf(context).width - 52) / 2).clamp(132.0, 190.0),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _metricLabel(entry.key.toString()),
                              style: const TextStyle(color: _muted),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              entry.value.toString(),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ];

    if (data is Map && data['items'] is List) data = data['items'];
    if (data is Map && data['records'] is List) data = data['records'];

    if (widget.isOverview && metrics != null) {
      return _overviewDashboard(metrics, metricCards);
    }

    final pushController = context.read<AdminAppController>();
    final pushComposer =
        widget.endpoint == 'admin/notifications' &&
                pushController.can('notifications.push')
            ? _PushNotificationComposer(
                controller: pushController,
                pushReady: pushReady,
                pushReadiness: pushReadiness,
                fcmSubscriptions: fcmSubscriptionCount,
                dispatchDriver: pushDispatchDriver,
                onQueued: _refresh,
              )
            : null;

    if (widget.endpoint == 'admin/app-config' && root != null) {
      return _AppConfigEditor(
        data: Map<String, dynamic>.from(root),
        controller: context.read<AdminAppController>(),
        onSaved: _refresh,
      );
    }

    final runtimeEditor = runtimeSettings == null
        ? null
        : _RuntimeSettingsEditor(
            settings: runtimeSettings,
            controller: context.read<AdminAppController>(),
            onSaved: _refresh,
          );
    final announcementsView = announcements.isEmpty
        ? null
        : _announcementSection(announcements);
    assert(() {
      debugPrint(
        'ADMIN_BRANCH endpoint=${widget.endpoint} page=${identityHashCode(this)} '
        'controller=${identityHashCode(context.read<AdminAppController>())} '
        'dataType=${data.runtimeType} '
        'listLength=${data is List ? data.length : '-'} '
        'metrics=${metricCards.length} '
        'announcementView=${announcementsView != null} '
        'runtimeEditor=${runtimeEditor != null}',
      );
      return true;
    }());

    if (data is List && metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pushComposer != null) ...[
            pushComposer,
            const SizedBox(height: 18),
          ],
          ...metricCards,
          if (announcementsView != null) ...[
            const SizedBox(height: 18),
            announcementsView,
          ],
          const SizedBox(height: 18),
          if (data.isEmpty)
            _EmptyState(
              icon: Icons.inbox_outlined,
              title: adminText(context, 'لا توجد عناصر في قائمة الإرسال', 'No delivery queue items'),
              detail: adminText(context, 'لا توجد رسائل Push في قائمة الانتظار حاليًا.', 'There are no push delivery queue records at this time.'),
            ),
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
        ],
      );
    }

    if (metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (runtimeEditor != null) runtimeEditor,
          ...metricCards,
        ],
      );
    }

    if (data is List && data.isEmpty) {
      if (runtimeEditor != null || announcementsView != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (runtimeEditor != null) runtimeEditor,
            if (announcementsView != null) announcementsView,
            _EmptyState(
              icon: Icons.inbox_outlined,
              title: adminText(context, 'لا توجد سجلات', 'No records'),
              detail: adminText(context, 'لم يُرجع الخادم أي سجلات إضافية لهذا القسم.', 'The server returned no additional records for this section.'),
            ),
          ],
        );
      }
      return _EmptyState(
        icon: Icons.inbox_outlined,
        title: adminText(context, 'لا توجد سجلات', 'No records'),
        detail: adminText(
          context,
          'لم يُرجع الخادم أي سجلات لهذا القسم.',
          'The server returned no records for this section.',
        ),
      );
    }

    if (data is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (runtimeEditor != null) runtimeEditor,
          if (announcementsView != null) announcementsView,
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
          if (pagination != null) _userPaginationFooter(pagination),
        ],
      );
    }

    if (runtimeEditor != null) return runtimeEditor;

    return _EmptyState(
      icon: Icons.verified_outlined,
      title: adminText(context, 'تم الاتصال بواجهة الإدارة', 'Connected to the admin API'),
      detail: adminText(
        context,
        'لم تُرجع الواجهة سجلات قابلة للعرض.',
        'The endpoint returned no displayable records.',
      ),
    );
  }

  Widget _announcementSection(List<dynamic> announcements) {
    final controller = context.read<AdminAppController>();
    assert(() {
      debugPrint(
        'ADMIN_ANNOUNCEMENT_SECTION page=${identityHashCode(this)} '
        'controller=${identityHashCode(controller)} '
        'count=${announcements.length} '
        'firstTitle=${announcements.isNotEmpty && announcements.first is Map ? announcements.first['title'] : '-'}',
      );
      return true;
    }());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          adminText(context, 'إعلانات صندوق RAVEN23 الداخلي', 'RAVEN23 in-app announcements'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        for (final value in announcements)
          if (value is Map) _announcementCard(value, controller),
      ],
    );
  }

  Widget _announcementCard(Map<dynamic, dynamic> item, AdminAppController controller) {
    final id = item['id']?.toString() ?? '';
    final target = item['target_user_email']?.toString();
    final canEdit = controller.can('notifications.publish');
    final canDelete = controller.can('notifications.delete');
    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: _raised,
          child: Icon(Icons.campaign_outlined, color: _accent),
        ),
        title: InkWell(
          onTap: () => _showRecordDetails(context, item),
          child: Text(
            item['title']?.toString() ??
                adminText(context, 'إعلان', 'Announcement'),
          ),
        ),
        subtitle: InkWell(
          onTap: () => _showRecordDetails(context, item),
          child: Text(
            [
              item['category']?.toString() ?? '',
              target == null || target.isEmpty
                  ? adminText(context, 'إعلان عام', 'Broadcast')
                  : target,
              item['published_at']?.toString() ?? '',
              item['body']?.toString() ?? '',
            ].where((value) => value.isNotEmpty).join(' • '),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing: (canEdit || canDelete) && id.isNotEmpty
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canEdit)
                    IconButton(
                      tooltip: adminText(context, 'تعديل الإعلان', 'Edit announcement'),
                      onPressed: () => _editAnnouncement(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  if (canDelete)
                    IconButton(
                      tooltip: adminText(context, 'حذف الإعلان', 'Delete announcement'),
                      onPressed: () => _deleteAnnouncement(id),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              )
            : null,
      ),
    );
  }

  Future<void> _editAnnouncement(Map<dynamic, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(context, 'تم تحديث الإعلان.', 'Announcement updated.');
    final title = TextEditingController(text: item['title']?.toString() ?? '');
    final body = TextEditingController(text: item['body']?.toString() ?? '');
    String category = item['category']?.toString() ?? 'info';
    final result = await _showDialogAndWaitForTransition<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل الإعلان المنشور', 'Edit published announcement')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 160,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'العنوان', 'Title')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: body,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 5000,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'المحتوى', 'Message')),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'التصنيف', 'Category')),
                    items: [
                      DropdownMenuItem(value: 'info', child: Text(adminText(dialogContext, 'معلومات', 'Information'))),
                      DropdownMenuItem(value: 'warning', child: Text(adminText(dialogContext, 'تحذير', 'Warning'))),
                      DropdownMenuItem(value: 'security', child: Text(adminText(dialogContext, 'أمان', 'Security'))),
                      DropdownMenuItem(value: 'update', child: Text(adminText(dialogContext, 'تحديث', 'Update'))),
                    ],
                    onChanged: (value) => setDialogState(() => category = value ?? 'info'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: title.text.trim().length < 2 || body.text.trim().length < 2
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'title': title.text.trim(),
                        'body': body.text.trim(),
                        'category': category,
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ التعديلات', 'Save changes')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
    if (result == null || !mounted) return;
    try {
      await controller.updateAnnouncement(
        id,
        title: result['title']!,
        body: result['body']!,
        category: result['category']!,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _deleteAnnouncement(String id) async {
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(context, 'تم حذف الإعلان.', 'Announcement deleted.');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'حذف الإعلان', 'Delete announcement')),
        content: Text(adminText(
          dialogContext,
          'سيُحذف الإعلان من صندوق المستخدمين. هذا لا يحذف سجلات تسليم Push.',
          'This removes the announcement from users’ in-app inboxes. It does not delete push-delivery records.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.deleteAnnouncement(id);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _userPaginationFooter(Map<dynamic, dynamic> pagination) {
    final page = int.tryParse(pagination['page']?.toString() ?? '') ?? _userPage;
    final lastPage = int.tryParse(pagination['last_page']?.toString() ?? '') ?? page;
    final total = int.tryParse(pagination['total']?.toString() ?? '') ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            IconButton(
              tooltip: adminText(context, 'الصفحة السابقة', 'Previous page'),
              onPressed: page <= 1 ? null : () => _changeUserPage(page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                adminText(context, 'صفحة $page من $lastPage • $total حساب', 'Page $page of $lastPage • $total accounts'),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: adminText(context, 'الصفحة التالية', 'Next page'),
              onPressed: page >= lastPage ? null : () => _changeUserPage(page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  void _changeUserPage(int page) {
    setState(() {
      _userPage = page;
      _future = _load();
    });
  }

  Widget _overviewDashboard(Map metrics, List<Widget> metricCards) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_surface, _raised],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _outline),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0x22FF0000),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.shield_moon_outlined, color: _accent, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adminText(context, 'مركز التحكم', 'Control center'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      adminText(context, 'ملخص تشغيلي مباشر لمنظومة RAVEN23.', 'A live operational summary of the RAVEN23 platform.'),
                      style: const TextStyle(color: _muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          adminText(context, 'مؤشرات النظام', 'System metrics'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        ...metricCards,
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.info_outline, color: _accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        adminText(
                          context,
                          'نطاق لوحة المعلومات',
                          'Dashboard scope',
                        ),
                        softWrap: true,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  adminText(
                    context,
                    'تعرض هذه اللوحة الأرقام التي يعيدها الخادم فقط. الإجراءات الحساسة تُنفذ من صفحاتها المخصصة وبصلاحيات مستقلة.',
                    'This dashboard displays server-returned metrics only. Sensitive actions run in their dedicated sections and require separate permissions.',
                  ),
                  style: const TextStyle(color: _muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }


  Future<void> _confirmDeleteDevice(Map<dynamic, dynamic> item) async {
    final deviceId = item['device_id']?.toString() ?? '';
    if (deviceId.isEmpty || item['access_status']?.toString() == 'blocked') {
      return;
    }
    final stableIdentity = item['stable_identity_available'] == true;
    final installationCount =
        int.tryParse(item['installation_count']?.toString() ?? '') ?? 1;
    final confirmed = await _showDialogAndWaitForTransition<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          adminText(dialogContext, 'حذف الجهاز نهائياً؟', 'Permanently delete this device?'),
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(adminText(
                dialogContext,
                stableIdentity
                    ? 'سيحذف هذا الإجراء الجهاز وجميع معرّفات التثبيت المرتبطة ببصمته الثابتة، وسيُلغي جلساته واشتراكات الإشعارات على جميع الحسابات المرتبطة.'
                    : 'لا توجد بصمة ثابتة لهذا السجل؛ سيحذف هذا الإجراء معرّف التثبيت المحدد فقط، وليس الأجهزة القديمة التي لا يمكن إثبات ارتباطها به.',
                stableIdentity
                    ? 'This removes the device and every installation UUID linked to its stable fingerprint, and revokes its sessions and push subscriptions across linked accounts.'
                    : 'No stable fingerprint is available. This removes only this installation UUID; older unverified installations are not assumed to be the same device.',
              )),
              const SizedBox(height: 12),
              Text(
                adminText(
                  dialogContext,
                  'عدد معرّفات التثبيت المرتبطة: $installationCount',
                  'Linked installation identifiers: $installationCount',
                ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                adminText(
                  dialogContext,
                  'لا يمكن التراجع عن الحذف. الأجهزة المحظورة يجب فك حظرها أولاً.',
                  'This cannot be undone. A blocked device must be restored before deletion.',
                ),
                style: const TextStyle(color: Color(0xFFFF7777)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'حذف الجهاز', 'Delete device')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.deleteDevice(deviceId);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(adminText(
          context,
          'تم حذف الجهاز وجلساته واشتراكاته المرتبطة.',
          'Device registrations, sessions and push subscriptions were deleted.',
        )),
      ));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _changeDeviceAccess(
    Map<dynamic, dynamic> item,
    String action,
  ) async {
    final deviceId = item['device_id']?.toString() ?? '';
    if (deviceId.isEmpty) return;

    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final blocking = action == 'block';
    final stableIdentityAvailable = item['stable_identity_available'] == true;
    String? reason;

    if (blocking) {
      final reasonController = TextEditingController();
      reason = await _showDialogAndWaitForTransition<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(
              adminText(dialogContext, 'حظر هذا الجهاز؟', 'Block this device?'),
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(adminText(
                    dialogContext,
                    stableIdentityAvailable
                        ? 'سيُمنع الجهاز عبر بصمته الثابتة، حتى عند تبديل الحساب أو إعادة تثبيت التطبيق، ما دامت هوية Android ثابتة.'
                        : 'هذا الجهاز لا يرسل بصمة ثابتة. سيمنع الحظر معرّف التثبيت الحالي فقط، وقد لا يستمر بعد مسح البيانات أو إعادة تثبيت التطبيق. اطلب تحديث التطبيق أولًا.',
                    stableIdentityAvailable
                        ? 'This device will be blocked by its stable fingerprint across account switches and ordinary app reinstalls, while the Android identity remains unchanged.'
                        : 'This device has no stable fingerprint. The block covers only its current installation UUID and may not survive app-data clearing or reinstall. Ask the user to update the app first.',
                  )),
                  const SizedBox(height: 14),
                  TextField(
                    controller: reasonController,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: adminText(
                        dialogContext,
                        'سبب الحظر',
                        'Block reason',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                onPressed: reasonController.text.trim().length < 2
                    ? null
                    : () => Navigator.of(dialogContext)
                        .pop(reasonController.text.trim()),
                style: FilledButton.styleFrom(backgroundColor: _accent),
                child: Text(
                  adminText(dialogContext, 'تأكيد الحظر', 'Confirm block'),
                ),
              ),
            ],
          ),
        ),
      );
      reasonController.dispose();
      if (reason == null || !mounted) return;
    } else {
      final confirmed = await _showDialogAndWaitForTransition<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            adminText(
              dialogContext,
              'استعادة هذا الجهاز؟',
              'Restore this device?',
            ),
          ),
          content: Text(adminText(
            dialogContext,
            'سيعود هذا الجهاز إلى الوصول المسموح به، بما في ذلك جلساته السابقة ما دامت صالحة.',
            'This device will regain access, including its existing sessions if they are still valid.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(
                adminText(dialogContext, 'فك الحظر', 'Restore device'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      await controller.updateDeviceAccessStatus(
        deviceId: deviceId,
        action: action,
        reason: reason,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(
          blocking
              ? adminText(context, 'تم حظر الجهاز.', 'Device blocked.')
              : adminText(context, 'تم فك حظر الجهاز.', 'Device restored.'),
        ),
      ));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _confirmRevokeAdministrator(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final membershipId = item['id']?.toString() ?? '';
    if (membershipId.isEmpty || item['role']?.toString() == 'owner') return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(context, 'تم إلغاء صلاحية المشرف.', 'Administrator access was revoked.');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          adminText(
            dialogContext,
            'إلغاء صلاحية المشرف؟',
            'Revoke administrator access?',
          ),
        ),
        content: Text(
          adminText(
            dialogContext,
            'سيتم إيقاف عضوية هذا الحساب وإلغاء جميع جلساته الإدارية الحالية.',
            'This disables the membership and revokes all of its active admin sessions.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'رجوع', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(
              adminText(dialogContext, 'إلغاء الصلاحية', 'Revoke'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;

    try {
      await controller.revokeAdministrator(membershipId);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  String _metricLabel(String key) {
    const labels = {
      'users': 'المستخدمون',
      'total_users': 'إجمالي المستخدمين',
      'verified_users': 'الحسابات الموثقة',
      'unverified_users': 'الحسابات غير الموثقة',
      'guest_users': 'حسابات الضيوف',
      'active_users': 'المستخدمون النشطون',
      'admins': 'المشرفون',
      'active_administrators': 'المشرفون النشطون',
      'active_sessions': 'الجلسات النشطة',
      'active_admin_sessions': 'جلسات الإدارة النشطة',
      'registered_devices': 'الأجهزة المسجلة',
      'push_subscriptions': 'اشتراكات الإشعارات',
      'notifications_pending': 'إشعارات قيد الانتظار',
      'notifications_failed': 'إشعارات فاشلة',
      'pending': 'قيد الانتظار',
      'processing': 'قيد المعالجة',
      'sent': 'تم الإرسال',
      'failed': 'فشل',
      'fcm_subscriptions': 'اشتراكات FCM',
      'onesignal_subscriptions': 'اشتراكات OneSignal',
      'releases': 'الإصدارات',
      'notifications': 'الإشعارات',
    };
    return labels[key] ?? key.replaceAll('_', ' ');
  }

  String _firstField(Map<dynamic, dynamic> item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];
      if (value != null && value.toString().isNotEmpty) {
        return value.toString();
      }
    }
    return adminText(context, 'سجل إداري', 'Admin record');
  }
}


class _AnnouncementComposer extends StatefulWidget {
  const _AnnouncementComposer({
    required this.controller,
    required this.onPublished,
  });

  final AdminAppController controller;
  final Future<void> Function() onPublished;

  @override
  State<_AnnouncementComposer> createState() => _AnnouncementComposerState();
}

class _AnnouncementComposerState extends State<_AnnouncementComposer> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _category = 'info';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_title.text.trim().length < 2 || _body.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(adminText(context, 'أدخل عنوانًا ومحتوى صحيحين.', 'Enter a valid title and message.')),
      ));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final success = adminText(context, 'تم نشر الإعلان في صندوق RAVEN23 الداخلي.', 'The announcement was published to the RAVEN23 in-app inbox.');
    setState(() => _busy = true);
    try {
      await widget.controller.publishAnnouncement(
        title: _title.text,
        body: _body.text,
        category: _category,
      );
      _title.clear();
      _body.clear();
      await widget.onPublished();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (context.mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                adminText(context, 'نشر إعلان داخل التطبيق', 'Publish an in-app announcement'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                adminText(
                  context,
                  'سيظهر الإعلان في صندوق الإعلانات داخل RAVEN23. هذا لا يرسل إشعار Push إلى الهاتف.',
                  'The announcement appears in the RAVEN23 in-app inbox. This does not send a device push notification.',
                ),
                style: const TextStyle(color: _muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                enabled: !_busy,
                maxLength: 160,
                decoration: InputDecoration(labelText: adminText(context, 'عنوان الإعلان', 'Announcement title')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                enabled: !_busy,
                minLines: 3,
                maxLines: 6,
                maxLength: 5000,
                decoration: InputDecoration(labelText: adminText(context, 'محتوى الإعلان', 'Announcement message')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(labelText: adminText(context, 'التصنيف', 'Category')),
                items: [
                  DropdownMenuItem(value: 'info', child: Text(adminText(context, 'معلومات', 'Information'))),
                  DropdownMenuItem(value: 'warning', child: Text(adminText(context, 'تحذير', 'Warning'))),
                  DropdownMenuItem(value: 'security', child: Text(adminText(context, 'أمان', 'Security'))),
                  DropdownMenuItem(value: 'update', child: Text(adminText(context, 'تحديث', 'Update'))),
                ],
                onChanged: _busy ? null : (value) => setState(() => _category = value ?? 'info'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _publish,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.campaign_outlined),
                label: Text(adminText(context, 'نشر الإعلان', 'Publish announcement')),
                style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      );
}

class _PushNotificationComposer extends StatefulWidget {
  const _PushNotificationComposer({
    required this.controller,
    required this.pushReady,
    this.pushReadiness = const <String, dynamic>{},
    required this.fcmSubscriptions,
    required this.dispatchDriver,
    required this.onQueued,
  });

  final AdminAppController controller;
  final bool pushReady;
  final Map<String, dynamic> pushReadiness;
  final int fcmSubscriptions;
  final String dispatchDriver;
  final Future<void> Function() onQueued;

  @override
  State<_PushNotificationComposer> createState() =>
      _PushNotificationComposerState();
}

class _PushNotificationComposerState extends State<_PushNotificationComposer> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _targetEmail = TextEditingController();
  String _audience = 'all';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _targetEmail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().length < 2 ||
        _title.text.trim().length > 100 ||
        _body.text.trim().length < 2 ||
        _body.text.trim().length > 1000 ||
        (_audience == 'user' &&
            !_targetEmail.text.trim().contains('@'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(adminText(
            context,
            'أكمل العنوان والمحتوى وبريد الحساب المستهدف بصورة صحيحة.',
            'Enter a valid title, message and target account email.',
          )),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final result = await widget.controller.sendPushNotification(
        title: _title.text,
        body: _body.text,
        audience: _audience,
        targetEmail: _audience == 'user' ? _targetEmail.text : null,
      );
      _title.clear();
      _body.clear();
      _targetEmail.clear();
      await widget.onQueued();
      if (!mounted || !messenger.mounted) return;
      final accounts = result['queued_accounts']?.toString() ?? '0';
      final devices = result['queued_devices']?.toString() ?? '0';
      final count = int.tryParse(devices) ?? 0;
      final message = count == 0
          ? adminText(
              context,
              'لم توجد أجهزة FCM نشطة لهذا الجمهور؛ لم يتم إنشاء عمليات تسليم.',
              'No active FCM subscriptions were found; no deliveries were queued.',
            )
          : adminText(
              context,
              'أُدرج الإشعار في طابور التسليم: $devices جهاز عبر $accounts حساب. هذا ليس إثبات وصول.',
              'Push queued for $devices devices across $accounts accounts. Queued is not proof of delivery.',
            );
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readinessLabel(String code, bool arabic) => switch (code) {
        'push_enabled' => arabic
            ? 'RAVEN23_PUSH_ENABLED غير مفعّل'
            : 'RAVEN23_PUSH_ENABLED is false',
        'provider_fcm' => arabic
            ? 'مزود الإشعارات ليس FCM'
            : 'Push provider is not FCM',
        'dispatch_driver_supported' => arabic
            ? 'مسار إرسال الإشعارات غير مدعوم'
            : 'Unsupported push dispatch driver',
        'service_account_json_present' => arabic
            ? 'بيانات Firebase Service Account غير موجودة'
            : 'Firebase Service Account JSON is missing',
        'service_account_json_valid' => arabic
            ? 'بيانات Firebase Service Account غير صالحة'
            : 'Firebase Service Account JSON is invalid',
        'project_id_present' => arabic
            ? 'معرّف مشروع Firebase غير موجود'
            : 'Firebase project ID is missing',
        'cloudflare_queue_configured' => arabic
            ? 'إعدادات Cloudflare Queue غير مكتملة'
            : 'Cloudflare Queue configuration is incomplete',
        _ => code,
      };

  @override
  Widget build(BuildContext context) {
    final missing = widget.pushReadiness['missing'] is List
        ? (widget.pushReadiness['missing'] as List)
            .map((value) => value.toString())
            .toList()
        : const <String>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'إشعار فوري عبر FCM', 'Live Push notification via FCM'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              adminText(
                context,
                'هذا مسار مستقل عن إعلان صندوق RAVEN23 الداخلي. تُرسل الرسالة إلى اشتراكات FCM النشطة عبر طابور آمن؛ والإدراج في الطابور لا يثبت وصول الإشعار إلى الهاتف.',
                'This is separate from the RAVEN23 in-app inbox. Messages are queued to active FCM subscriptions through the protected outbox; queueing does not prove phone receipt.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'اشتراكات FCM المسجلة: ${widget.fcmSubscriptions}',
                'Registered FCM subscriptions: ${widget.fcmSubscriptions}',
              ),
              style: const TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              adminText(
                context,
                'مسار التسليم: ${widget.dispatchDriver}',
                'Delivery route: ${widget.dispatchDriver}',
              ),
              style: const TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
            if (!widget.pushReady) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _raised,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adminText(
                        context,
                        'لم يجهز الخادم إرسال FCM بعد. هذه أسباب التعطيل التي أبلغ بها الباك إند:',
                        'The server has not prepared FCM delivery. Backend readiness checks report:',
                      ),
                      style: const TextStyle(color: _muted, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    if (missing.isEmpty)
                      Text(
                        adminText(
                          context,
                          'لا تتوفر تفاصيل التشخيص بعد. حدّث الباك إند ثم أعد تحميل الصفحة.',
                          'No readiness details are available yet. Update the backend and reload this page.',
                        ),
                        style: const TextStyle(color: _muted),
                      )
                    else
                      for (final code in missing)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline, size: 17, color: Color(0xFFFF7777)),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  _readinessLabel(code, Localizations.localeOf(context).languageCode == 'ar'),
                                  style: const TextStyle(color: _muted, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _audience,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: adminText(context, 'الجمهور المستهدف', 'Target audience'),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(adminText(context, 'كل الأجهزة المسجلة', 'All registered devices')),
                  ),
                  DropdownMenuItem(
                    value: 'user',
                    child: Text(adminText(context, 'حساب محدد بالبريد', 'One account by email')),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _audience = value ?? 'all'),
              ),
              if (_audience == 'user') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _targetEmail,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: adminText(context, 'بريد حساب RAVEN23 المستهدف', 'Target RAVEN23 account email'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                enabled: !_busy,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: adminText(context, 'عنوان إشعار Push', 'Push notification title'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: adminText(context, 'نص إشعار Push', 'Push notification message'),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(adminText(context, 'إرسال إشعار Push', 'Send Push notification')),
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RuntimeSettingsEditor extends StatefulWidget {
  const _RuntimeSettingsEditor({
    required this.settings,
    required this.controller,
    required this.onSaved,
  });

  final Map<String, dynamic> settings;
  final AdminAppController controller;
  final Future<void> Function() onSaved;

  @override
  State<_RuntimeSettingsEditor> createState() => _RuntimeSettingsEditorState();
}

class _RuntimeSettingsEditorState extends State<_RuntimeSettingsEditor> {
  late bool _maintenanceMode;
  late final TextEditingController _message;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _maintenanceMode = widget.settings['maintenance_mode'] == true;
    _message = TextEditingController(text: widget.settings['maintenance_message']?.toString() ?? '');
  }

  @override
  void didUpdateWidget(covariant _RuntimeSettingsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saving && oldWidget.settings != widget.settings) {
      _maintenanceMode = widget.settings['maintenance_mode'] == true;
      _message.text = widget.settings['maintenance_message']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final success = adminText(context, 'تم حفظ إعدادات الصيانة وتسجيلها في سجل العمليات.', 'Maintenance settings saved and recorded in the audit log.');
    setState(() => _saving = true);
    try {
      await widget.controller.updateRuntimeSettings(
        maintenanceMode: _maintenanceMode,
        message: _message.text,
      );
      await widget.onSaved();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (context.mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.controller.can('config.write');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'التحكم الفعلي في النظام', 'Live system controls'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              adminText(context, 'تغيير وضع الصيانة ورسالة الصيانة العامة. لا تُعرض مفاتيح البيئة أو الأسرار هنا.', 'Change maintenance mode and its public message. Environment variables and secrets are never exposed here.'),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _maintenanceMode,
              activeThumbColor: _accent,
              onChanged: !canEdit || _saving ? null : (value) => setState(() => _maintenanceMode = value),
              title: Text(adminText(context, 'وضع الصيانة', 'Maintenance mode')),
              subtitle: Text(_maintenanceMode
                  ? adminText(context, 'مفعّل: ستُرفض عمليات دخول المستخدمين العادية.', 'Enabled: ordinary user sign-in and platform access are blocked.')
                  : adminText(context, 'متوقف: المنظومة تعمل بصورة طبيعية.', 'Disabled: the platform operates normally.')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              enabled: canEdit && !_saving,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: adminText(context, 'رسالة الصيانة', 'Maintenance message')),
            ),
            if (!canEdit)
              Text(
                adminText(context, 'تحتاج إلى صلاحية config.write لتعديل هذه الإعدادات.', 'The config.write permission is required to change these settings.'),
                style: const TextStyle(color: _muted),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: !canEdit || _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_outlined),
              label: Text(adminText(context, 'حفظ إعدادات النظام', 'Save system settings')),
              style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserActionPanel extends StatefulWidget {
  const _UserActionPanel({
    required this.item,
    required this.controller,
    required this.onChanged,
  });

  final Map<dynamic, dynamic> item;
  final AdminAppController controller;
  final Future<void> Function() onChanged;

  @override
  State<_UserActionPanel> createState() => _UserActionPanelState();
}

class _UserActionPanelState extends State<_UserActionPanel> {
  bool _busy = false;

  String get _id => widget.item['id']?.toString() ?? '';
  String get _email => widget.item['email']?.toString() ?? '';
  bool get _isAdmin => widget.item['is_admin'] == true;

  bool get _hasActiveAdFree {
    final values = widget.item['entitlements'];
    if (values is! List) return false;
    return values.any((value) =>
        value is Map && value['code'] == 'ad_free' && value['active'] == true);
  }

  Future<bool> _confirm(String title, String message) async {
    final navigator = Navigator.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تأكيد', 'Confirm')),
          ),
        ],
      ),
    );
    return result == true && navigator.mounted;
  }

  Future<void> _run(
    Future<void> Function() action,
    String success, {
    bool closeSheet = false,
  }) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted || !navigator.mounted || !messenger.mounted) return;
      await widget.onChanged();
      if (!mounted || !navigator.mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
      if (closeSheet) navigator.pop();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suspend() async {
    final reason = TextEditingController();
    final successMessage = adminText(
      context,
      'تم تعليق الحساب وإلغاء جلساته.',
      'The account was suspended and its sessions revoked.',
    );
    final value = await _showDialogAndWaitForTransition<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'تعليق حساب المستخدم', 'Suspend user account')),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: InputDecoration(labelText: adminText(dialogContext, 'سبب التعليق', 'Reason for suspension')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(reason.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تعليق الحساب', 'Suspend account')),
          ),
        ],
      ),
    );
    reason.dispose();
    if (value == null || !mounted) return;
    await _run(
      () => widget.controller.suspendUser(_id, reason: value),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _restore() async {
    final title = adminText(context, 'استعادة الحساب', 'Restore account');
    final message = adminText(
      context,
      'سيُعاد السماح للحساب بتسجيل الدخول واستخدام الخدمات.',
      'This account will be allowed to sign in and use the platform again.',
    );
    final successMessage = adminText(
      context,
      'تمت استعادة الحساب.',
      'The account was restored.',
    );
    final ok = await _confirm(title, message);
    if (!ok || !mounted) return;
    await _run(
      () => widget.controller.restoreUser(_id),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _revokeSessions() async {
    final title = adminText(context, 'إلغاء جلسات المستخدم', 'Revoke user sessions');
    final message = adminText(
      context,
      'سيتم إبطال جميع جلسات RAVEN23 النشطة لهذا المستخدم.',
      'All active RAVEN23 user sessions will be invalidated.',
    );
    final successMessage = adminText(
      context,
      'تم إلغاء جلسات المستخدم.',
      'User sessions were revoked.',
    );
    final ok = await _confirm(title, message);
    if (!ok || !mounted) return;
    await _run(
      () => widget.controller.revokeUserSessions(_id),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _warn() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final successMessage = adminText(
      context,
      'تم إرسال التحذير إلى صندوق المستخدم.',
      'The warning was added to the user inbox.',
    );
    final result = await _showDialogAndWaitForTransition<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'إرسال تحذير للمستخدم', 'Send user warning')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  maxLength: 160,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: adminText(dialogContext, 'عنوان التحذير', 'Warning title')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: body,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 5000,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: adminText(dialogContext, 'نص التحذير', 'Warning message')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: title.text.trim().length < 2 || body.text.trim().length < 2
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'title': title.text.trim(),
                        'body': body.text.trim(),
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'إرسال التحذير', 'Send warning')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
    if (result == null || !mounted) return;
    await _run(
      () => widget.controller.warnUser(_id, title: result['title']!, body: result['body']!),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _manageEntitlement() async {
    if (_hasActiveAdFree) {
      final title = adminText(
        context,
        'إلغاء ميزة إزالة الإعلانات',
        'Revoke ad-free entitlement',
      );
      final message = adminText(
        context,
        'سيتم تسجيل حدث إلغاء في سجل الاشتراكات وإيقاف الاستحقاق.',
        'A revocation event will be recorded in the subscription ledger and the entitlement will be stopped.',
      );
      final successMessage = adminText(
        context,
        'تم إلغاء الاستحقاق.',
        'The entitlement was revoked.',
      );
      final ok = await _confirm(title, message);
      if (!ok || !mounted) return;
      await _run(
        () => widget.controller.updateUserEntitlement(_id, action: 'revoke'),
        successMessage,
        closeSheet: true,
      );
      return;
    }

    final successMessage = adminText(
      context,
      'تم منح إزالة الإعلانات وتسجيل الحدث.',
      'Ad-free access was granted and recorded.',
    );
    final daysController = TextEditingController(text: '30');
    final raw = await _showDialogAndWaitForTransition<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'منح إزالة الإعلانات', 'Grant ad-free access')),
        content: TextField(
          controller: daysController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: adminText(dialogContext, 'المدة بالأيام (1–3650)', 'Duration in days (1–3650)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(daysController.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'منح الاستحقاق', 'Grant access')),
          ),
        ],
      ),
    );
    daysController.dispose();
    final days = int.tryParse(raw ?? '');
    if (days == null || days < 1 || days > 3650 || !mounted) return;
    await _run(
      () => widget.controller.updateUserEntitlement(_id, action: 'grant', days: days),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _delete() async {
    final emailController = TextEditingController();
    final successMessage = adminText(
      context,
      'تم حذف حساب المستخدم.',
      'The user account was deleted.',
    );
    final wallet = widget.item['wallet'];
    final balance = wallet is Map
        ? int.tryParse(wallet['balance_cents']?.toString() ?? '0') ?? 0
        : 0;
    final currency = wallet is Map
        ? wallet['currency']?.toString() ?? 'USD'
        : 'USD';
    bool acknowledge = false;
    final result = await _showDialogAndWaitForTransition<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'حذف حساب المستخدم نهائيًا', 'Permanently delete user account')),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(adminText(dialogContext, 'هذا الإجراء غير قابل للتراجع. اكتب البريد الإلكتروني الكامل لتأكيد الهوية.', 'This action cannot be undone. Type the exact account email to confirm the identity.')),
                const SizedBox(height: 16),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: _email),
                ),
                if (balance > 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    adminText(
                      dialogContext,
                      'تنبيه: رصيد المحفظة الحالي ${(balance / 100).toStringAsFixed(2)} $currency وسيُفقد مع حذف الحساب.',
                      'Warning: the current wallet balance is ${(balance / 100).toStringAsFixed(2)} $currency and will be lost when the account is deleted.',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: acknowledge,
                    onChanged: (value) => setDialogState(() => acknowledge = value ?? false),
                    title: Text(adminText(dialogContext, 'أقرّ بفقدان رصيد المحفظة', 'I acknowledge the wallet credit loss')),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
            FilledButton(
              onPressed: emailController.text.trim().toLowerCase() != _email.toLowerCase() || (balance > 0 && !acknowledge)
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'email': emailController.text.trim(),
                        'acknowledge': acknowledge,
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حذف نهائي', 'Delete permanently')),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    if (result == null || !mounted) return;
    await _run(
      () => widget.controller.deleteUser(
        _id,
        email: result['email'].toString(),
        acknowledgeWalletCredit: result['acknowledge'] == true,
      ),
      successMessage,
      closeSheet: true,
    );
  }

  Widget _actionButton(String title, IconData icon, VoidCallback action) =>
      OutlinedButton.icon(
        onPressed: _busy ? null : action,
        icon: Icon(icon, size: 18),
        label: Text(title),
      );

  Widget _spacedActionButton(
    String title,
    IconData icon,
    VoidCallback action,
  ) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _actionButton(title, icon, action),
      );

  @override
  Widget build(BuildContext context) {
    final permissions = widget.controller;
    if (_isAdmin) {
      return const _Notice(
        text: 'Administrator and owner accounts are protected from user lifecycle actions. Manage their access in the Administrators section.',
      );
    }
    final suspended = widget.item['account_status']?.toString() == 'suspended';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Text(
          adminText(context, 'إجراءات إدارة الحساب', 'Account management actions'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        if (permissions.can('users.suspend') && !suspended)
          _spacedActionButton(adminText(context, 'تعليق الحساب', 'Suspend account'), Icons.pause_circle_outline, _suspend),
        if (permissions.can('users.restore') && suspended)
          _spacedActionButton(adminText(context, 'استعادة الحساب', 'Restore account'), Icons.play_circle_outline, _restore),
        if (permissions.can('users.sessions.revoke'))
          _spacedActionButton(adminText(context, 'إلغاء الجلسات', 'Revoke sessions'), Icons.phonelink_erase, _revokeSessions),
        if (permissions.can('users.subscription.manage'))
          _spacedActionButton(
            _hasActiveAdFree
                ? adminText(context, 'إلغاء إزالة الإعلانات', 'Revoke ad-free')
                : adminText(context, 'منح إزالة الإعلانات', 'Grant ad-free'),
            Icons.card_membership_outlined,
            _manageEntitlement,
          ),
        if (permissions.can('users.warn'))
          _spacedActionButton(adminText(context, 'إرسال تحذير', 'Send warning'), Icons.warning_amber_outlined, _warn),
        if (permissions.can('users.delete'))
          _spacedActionButton(adminText(context, 'حذف الحساب', 'Delete account'), Icons.delete_forever_outlined, _delete),
        if (_busy) const LinearProgressIndicator(color: _accent),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(icon, size: 36, color: _muted),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, height: 1.5),
              ),
            ],
          ),
        ),
      );
}


class _AppConfigEditor extends StatefulWidget {
  const _AppConfigEditor({
    required this.data,
    required this.controller,
    required this.onSaved,
  });

  final Map<String, dynamic> data;
  final AdminAppController controller;
  final Future<void> Function() onSaved;

  @override
  State<_AppConfigEditor> createState() => _AppConfigEditorState();
}

class _AppConfigEditorState extends State<_AppConfigEditor> {
  late final TextEditingController _json;
  int? _draftId;
  bool _dirty = false;
  bool _busy = false;
  bool _syncOnNextData = false;

  bool get _canPublish => widget.controller.can('config.publish');

  Map<String, dynamic> _defaults() => {
        'features': {
          'enable_stream': true,
          'enable_download': true,
          'enable_live_tv': true,
          'enable_ott': true,
        },
        'branding': {
          'app_logo_url': '',
          'cinemax_logo': 'default',
        },
        'network': {
          'flixquest_api_instances': <String>[],
          'flixquest_api_url_v2': '',
          'tmdb_proxy': '',
        },
        'ads': {
          'banner_ad_network': 'adsterra',
          'hosted_banner_mode': 'stack',
          'unity_game_id_android': '5445375',
          'unity_banner_placement_id': 'Banner_Android',
          'unity_test_mode': false,
        },
        'banners': <dynamic>[],
        'occasional_theme': {
          'schema_version': 2,
          'enabled': false,
          'allow_user_selection': false,
          'effects_enabled': true,
          'allow_user_effects_toggle': false,
          'default_theme_id': '',
          'active_theme_id': '',
          'themes': <dynamic>[],
        },
      };

  @override
  void initState() {
    super.initState();
    final initial = _initialDraftOrActive();
    _draftId = initial.$1;
    _json = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(initial.$2));
  }

  (int?, Map<String, dynamic>) _initialDraftOrActive() {
    final drafts = widget.data['drafts'];
    if (_canPublish && drafts is List && drafts.isNotEmpty && drafts.first is Map) {
      final draft = Map<String, dynamic>.from(drafts.first as Map);
      final payload = draft['payload'];
      if (payload is Map) {
        return (
          int.tryParse(draft['id']?.toString() ?? ''),
          Map<String, dynamic>.from(payload),
        );
      }
    }
    final active = widget.data['active'];
    if (active is Map && active['payload'] is Map) {
      final item = Map<String, dynamic>.from(active);
      return (
        null,
        Map<String, dynamic>.from(item['payload'] as Map),
      );
    }
    return (null, _defaults());
  }

  @override
  void didUpdateWidget(covariant _AppConfigEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (((!_dirty && !_busy) || _syncOnNextData) && oldWidget.data != widget.data) {
      final initial = _initialDraftOrActive();
      _draftId = initial.$1;
      _json.text = const JsonEncoder.withIndent('  ').convert(initial.$2);
      _dirty = false;
      _syncOnNextData = false;
    }
  }

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Map<String, dynamic> _parsePayload() {
    final decoded = jsonDecode(_json.text);
    if (decoded is! Map) {
      throw const FormatException('The root JSON value must be an object.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _saveDraft() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final payload = _parsePayload();
      final revision = _draftId == null
          ? await widget.controller.createAppConfigDraft(payload)
          : await widget.controller.updateAppConfigDraft(
              revisionId: _draftId!,
              payload: payload,
            );
      _draftId = int.tryParse(revision['id']?.toString() ?? '') ?? _draftId;
      _dirty = false;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(adminText(
            context,
            'تم حفظ مسودة إعدادات التطبيق.',
            'App configuration draft saved.',
          )),
        ),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishDraft() async {
    final id = _draftId;
    if (id == null || !_canPublish) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'نشر إعدادات التطبيق؟', 'Publish app configuration?')),
        content: Text(adminText(
          dialogContext,
          'سيتم تفعيل هذه النسخة فورًا على العملاء الذين يجلبون إعدادات Laravel. ستبقى النسخ السابقة محفوظة للاسترجاع.',
          'This revision becomes active for clients fetching Laravel configuration. Previous published revisions remain available for restore.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'نشر', 'Publish')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.controller.publishAppConfigDraft(id);
      _dirty = false;
      _draftId = null;
      _syncOnNextData = true;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم نشر إعدادات التطبيق.', 'App configuration published.'))),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreRevision(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'استرجاع نسخة منشورة؟', 'Restore published revision?')),
        content: Text(adminText(
          dialogContext,
          'سيتم إنشاء نسخة منشورة جديدة من محتوى النسخة المحددة. لن يتم حذف أي سجل تاريخي.',
          'A new published revision will be created from this snapshot. No historical revision will be deleted.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'استرجاع', 'Restore')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.controller.restoreAppConfigRevision(id);
      _dirty = false;
      _draftId = null;
      _syncOnNextData = true;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم إنشاء نسخة استرجاع ونشرها.', 'A new restore revision was published.'))),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _loadDraft(Map<dynamic, dynamic> item) {
    final payload = item['payload'];
    if (payload is! Map) return;
    setState(() {
      _draftId = int.tryParse(item['id']?.toString() ?? '');
      _json.text = const JsonEncoder.withIndent('  ').convert(payload);
      _dirty = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.data['active'];
    final drafts = widget.data['drafts'] is List
        ? (widget.data['drafts'] as List).whereType<Map>().toList()
        : <Map>[];
    final history = widget.data['history'] is List
        ? (widget.data['history'] as List).whereType<Map>().toList()
        : <Map>[];
    final activeId = active is Map ? active['id']?.toString() : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  adminText(context, 'إعدادات التطبيق المنشورة', 'Published app configuration'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  activeId == null
                      ? adminText(context, 'لا توجد نسخة منشورة بعد؛ سيستخدم التطبيق القيم الافتراضية الآمنة.', 'No revision is published yet; clients use safe defaults.')
                      : adminText(context, 'النسخة النشطة رقم $activeId', 'Active revision #$activeId'),
                  style: const TextStyle(color: _muted),
                ),
                const SizedBox(height: 8),
                Text(
                  adminText(
                    context,
                    'يُسمح فقط بالحقول العامة المحددة. لا تضع مفاتيح API أو أسرارًا أو عنوان الخادم هنا؛ سيرفض الخادم الحقول غير المعتمدة.',
                    'Only allowlisted public fields are accepted. Do not enter API keys, secrets or the backend URL; the server rejects unsupported fields.',
                  ),
                  style: const TextStyle(color: _muted, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _draftId == null
                      ? adminText(context, 'إنشاء مسودة إعدادات', 'Create configuration draft')
                      : adminText(context, 'تعديل المسودة رقم $_draftId', 'Edit draft #$_draftId'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _json,
                  readOnly: !_canPublish || _busy,
                  minLines: 14,
                  maxLines: 28,
                  maxLength: 30000,
                  keyboardType: TextInputType.multiline,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: InputDecoration(
                    hintText: '{\n  "features": { ... }\n}',
                    helperText: adminText(context, 'JSON منظم — تُراجع صحة كل قسم عند الحفظ.', 'Structured JSON — each section is validated when saved.'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() => _dirty = true),
                ),
                if (!_canPublish)
                  Text(
                    adminText(context, 'تحتاج إلى صلاحية config.publish لإنشاء المسودات أو نشرها.', 'The config.publish permission is required to create or publish drafts.'),
                    style: const TextStyle(color: _muted),
                  ),
                const SizedBox(height: 12),
                if (_canPublish)
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _saveDraft,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(adminText(context, 'حفظ المسودة', 'Save draft')),
                      ),
                      FilledButton.icon(
                        onPressed: _busy || _draftId == null || _dirty ? null : _publishDraft,
                        icon: _busy
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.publish_outlined),
                        label: Text(adminText(context, 'نشر النسخة', 'Publish revision')),
                        style: FilledButton.styleFrom(backgroundColor: _accent),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (_canPublish && drafts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(adminText(context, 'المسودات المحفوظة', 'Saved drafts'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  for (final item in drafts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(adminText(context, 'مسودة رقم ${item['id']}', 'Draft #${item['id']}')),
                      subtitle: Text(item['created_at']?.toString() ?? ''),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _loadDraft(item),
                        child: Text(adminText(context, 'تحميل', 'Load')),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (history.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(adminText(context, 'سجل النسخ المنشورة', 'Published revision history'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  for (final item in history)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history, color: _muted),
                      title: Text(adminText(context, 'نسخة رقم ${item['id']}', 'Revision #${item['id']}')),
                      subtitle: Text(item['published_at']?.toString() ?? ''),
                      trailing: _canPublish
                          ? TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _restoreRevision(
                                        int.tryParse(item['id']?.toString() ?? '') ?? 0,
                                      ),
                              child: Text(adminText(context, 'استرجاع', 'Restore')),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
).hasMatch(deviceId)) {
      throw const AdminApiException('Invalid device identifier.');
    }
    if (!can('devices.delete')) {
      throw const AdminApiException('Device deletion permission is required.');
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    await client.deleteAdmin('admin/devices/$deviceId');
  }

  Future<dynamic> loadResource(
    String endpoint, {
    required String permission,
    Map<String, dynamic>? query,
  }) async {
    if (!can(permission)) {
      throw const AdminApiException(
        'This administrator does not have permission to view the section.',
      );
    }
    final client = apiClient;
    if (client == null) {
      throw const AdminApiException('The administrator API is not configured.');
    }
    return client.getAdmin(endpoint, queryParameters: query);
  }

  Future<void> logout() async {
    isBusy = true;
    notifyListeners();
    try {
      await authRepository?.logout();
    } catch (_) {
      // Local token removal is guaranteed by the repository's finally block.
    }
    try {
      // Clear Credential Manager's account relationship as well as the ADMIN
      // bearer session so the next Google authentication is a fresh flow.
      await _googleIdentity.signOut();
    } catch (_) {
      // A Google sign-out failure must not keep the administrator logged in.
    } finally {
      session = null;
      challengeId = null;
      mfaSetupSecret = null;
      isBusy = false;
      notifyListeners();
    }
  }
}

String adminText(BuildContext context, String arabic, String english) {
  return Localizations.localeOf(context).languageCode == 'ar'
      ? arabic
      : english;
}

class RavenAdminBootstrap extends StatefulWidget {
  const RavenAdminBootstrap({super.key});

  @override
  State<RavenAdminBootstrap> createState() => _RavenAdminBootstrapState();
}

class _RavenAdminBootstrapState extends State<RavenAdminBootstrap> {
  late final AdminAppController _controller;

  @override
  void initState() {
    super.initState();
    const apiRoot = String.fromEnvironment(
      'RAVEN23_ADMIN_API_URL',
      defaultValue: AdminEnvironment.defaultApiRoot,
    );
    final apiUri = AdminEnvironment.parseApiRoot(apiRoot, debug: !bool.fromEnvironment('dart.vm.product'));
    final tokenStore = SecureAdminTokenStore();
    final client =
        apiUri == null ? null : AdminApiClient(baseUri: apiUri, tokenStore: tokenStore);
    final auth = client == null
        ? null
        : AdminAuthRepository(apiClient: client, tokenStore: tokenStore);
    _controller = AdminAppController(
      backendConfigured: client != null,
      apiClient: client,
      authRepository: auth,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RavenAdminApp(controller: _controller);
}

/// The ADMIN application view, separated from secure-storage bootstrap so the
/// real navigation and responsive layouts can be exercised in widget tests.
class RavenAdminApp extends StatefulWidget {
  const RavenAdminApp({
    required this.controller,
    super.key,
  });

  final AdminAppController controller;

  @override
  State<RavenAdminApp> createState() => _RavenAdminAppState();
}

class _RavenAdminAppState extends State<RavenAdminApp> {
  late Locale _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.controller.locale;
    widget.controller.addListener(_handleControllerChange);
  }

  @override
  void didUpdateWidget(covariant RavenAdminApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_handleControllerChange);
    _locale = widget.controller.locale;
    widget.controller.addListener(_handleControllerChange);
  }

  void _handleControllerChange() {
    final nextLocale = widget.controller.locale;
    if (!mounted || nextLocale == _locale) return;
    setState(() => _locale = nextLocale);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AdminAppController>.value(
      value: widget.controller,
      child: MaterialApp(
        title: 'RAVEN23 ADMIN',
        debugShowCheckedModeBanner: false,
        theme: _adminTheme(),
        locale: _locale,
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _AdminAppHome(),
      ),
    );
  }
}

/// Keeps session routing reactive inside the existing Navigator instead of
/// rebuilding MaterialApp (and replacing its Navigator) for every API update.
class _AdminAppHome extends StatelessWidget {
  const _AdminAppHome();

  @override
  Widget build(BuildContext context) {
    return Consumer<AdminAppController>(
      builder: (context, state, child) {
        if (state.isRestoring) return const _RestorePage();
        if (state.session == null) return const _AdminSignInPage();
        return const _AdminShell();
      },
    );
  }
}

ThemeData _adminTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: _accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: _accent,
    onPrimary: Colors.white,
    surface: _surface,
    onSurface: const Color(0xFFF6F6F6),
    outline: _outline,
    error: const Color(0xFFFF6B6B),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: _page,
    fontFamily: 'Figtree',
    textTheme: ThemeData.dark().textTheme.apply(
          fontFamily: 'Figtree',
          bodyColor: const Color(0xFFF6F6F6),
          displayColor: const Color(0xFFF6F6F6),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: _page,
      foregroundColor: Color(0xFFF6F6F6),
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: _surface,
      elevation: 0,
      // Keep independent sections visually separated when cards are stacked.
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: _outline),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      minVerticalPadding: 8,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _accent, width: 1.4),
      ),
    ),
    dividerColor: _outline,
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: _surface,
      indicatorColor: Color(0x33FF0000),
    ),
  );
}

class _RestorePage extends StatelessWidget {
  const _RestorePage();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: _accent),
        ),
      );
}

class _AdminSignInPage extends StatefulWidget {
  const _AdminSignInPage();

  @override
  State<_AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends State<_AdminSignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _otp = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _submit(AdminAppController state) async {
    if (state.challengeId == null) {
      await state.beginLogin(email: _email.text, password: _password.text);
    } else {
      await state.verifyMfa(_otp.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final mfa = state.challengeId != null;
    final width = MediaQuery.sizeOf(context).width;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width > 600 ? 430 : 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _BrandHeader(),
                  const SizedBox(height: 34),
                  Text(
                    adminText(context, 'منطقة وصول مقيّدة', 'Restricted access'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    adminText(
                      context,
                      'استخدم بيانات حساب RAVEN23 نفسها أو حساب Google المرتبط به. يجب منح الحساب صلاحية ADMIN مسبقًا.',
                      'Use your existing RAVEN23 credentials or its linked Google account. ADMIN access must already be granted to that account.',
                    ),
                    style: const TextStyle(color: _muted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  if (!state.backendConfigured)
                    _Notice(
                      text: adminText(
                        context,
                        'واجهة الإدارة غير مهيأة. لن يتم السماح بالدخول دون عنوان خادم صالح.',
                        'The admin API is not configured. Sign-in is disabled until a valid server URL is provided.',
                      ),
                    ),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _Notice(text: state.errorMessage!, danger: true),
                  ],
                  if (!mfa) ...[
                    TextField(
                      controller: _email,
                      enabled: !state.isBusy && state.backendConfigured,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: adminText(
                          context,
                          'بريد حساب RAVEN23',
                          'RAVEN23 account email',
                        ),
                        prefixIcon: const Icon(Icons.alternate_email),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _password,
                      enabled: !state.isBusy && state.backendConfigured,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: adminText(context, 'كلمة المرور', 'Password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                      ),
                      onSubmitted: (_) => _submit(state),
                    ),
                  ] else ...[
                    Text(
                      adminText(context, 'تحقق إضافي مطلوب', 'Additional verification required'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      adminText(
                        context,
                        'أضف مفتاح الإعداد التالي إلى تطبيق Authenticator لديك، ثم أدخل الرمز المكوّن من 6 أرقام. احتفظ بالمفتاح سرًا.',
                        'Add the setup key below to your authenticator app, then enter its six-digit code. Keep this key private.',
                      ),
                      style: const TextStyle(color: _muted, height: 1.5),
                    ),
                    if (state.mfaSetupSecret != null) ...[
                      const SizedBox(height: 16),
                      SelectableText(
                        state.mfaSetupSecret!,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        adminText(
                          context,
                          'هذه خطوة الإعداد الأولى فقط. لا تغلق الصفحة قبل إضافة المفتاح إلى تطبيق المصادقة.',
                          'This is a one-time enrollment key. Add it to your authenticator before leaving this screen.',
                        ),
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _otp,
                      enabled: !state.isBusy,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: adminText(context, 'رمز التحقق', 'Verification code'),
                        prefixIcon: const Icon(Icons.verified_user_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: state.isBusy || !state.backendConfigured
                        ? null
                        : () => _submit(state),
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: state.isBusy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            mfa
                                ? adminText(context, 'تحقق ودخول', 'Verify and sign in')
                                : adminText(context, 'تسجيل الدخول', 'Sign in'),
                          ),
                  ),
                  if (!mfa) ...[
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: state.isBusy || !state.backendConfigured
                          ? null
                          : state.beginGoogleLogin,
                      icon: const Icon(Icons.account_circle_outlined),
                      label: Text(
                        adminText(context, 'المتابعة باستخدام Google', 'Continue with Google'),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(50),
                        side: const BorderSide(color: _outline),
                      ),
                    ),
                  ],
                  if (mfa)
                    TextButton(
                      onPressed: state.isBusy
                          ? null
                          : () {
                              state.cancelMfa();
                              _otp.clear();
                            },
                      child: Text(adminText(context, 'إلغاء المحاولة', 'Cancel attempt')),
                    ),
                  const SizedBox(height: 22),
                  const Divider(),
                  const SizedBox(height: 16),
                  Text(
                    adminText(
                      context,
                      'لا يوجد تسجيل عام. سجّل بحساب RAVEN23 نفسه، ويجب أن يكون المالك قد منح هذا الحساب صلاحية ADMIN.',
                      'There is no public registration. Sign in with the same RAVEN23 account after its owner grants ADMIN access.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: state.toggleLocale,
                      icon: const Icon(Icons.language, size: 18),
                      label: Text(adminText(context, 'English', 'العربية')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _outline),
            ),
            child: SvgPicture.asset(
              'assets/images/raven23_mark.svg',
              width: 48,
              height: 48,
              colorFilter: const ColorFilter.mode(_accent, BlendMode.srcIn),
              semanticsLabel: 'RAVEN23',
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'RAVEN23',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 24,
              letterSpacing: 2,
            ),
          ),
          const Text(
            'ADMIN CONSOLE',
            style: TextStyle(
              color: _accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 2.4,
            ),
          ),
        ],
      );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: danger ? const Color(0x22FF6B6B) : _surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: danger ? const Color(0x66FF6B6B) : _outline,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: danger ? const Color(0xFFFFA0A0) : _muted,
            height: 1.45,
          ),
        ),
      );
}

class _AdminDestination {
  const _AdminDestination({
    required this.titleAr,
    required this.titleEn,
    required this.endpoint,
    required this.permission,
    required this.icon,
  });

  final String titleAr;
  final String titleEn;
  final String endpoint;
  final String permission;
  final IconData icon;
}

class _AdminShell extends StatefulWidget {
  const _AdminShell();

  @override
  State<_AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<_AdminShell> {
  int _selectedIndex = 0;

  static const _destinations = <_AdminDestination>[
    _AdminDestination(
      titleAr: 'نظرة عامة',
      titleEn: 'Overview',
      endpoint: 'admin/overview',
      permission: 'dashboard.read',
      icon: Icons.dashboard_outlined,
    ),
    _AdminDestination(
      titleAr: 'المستخدمون',
      titleEn: 'Users',
      endpoint: 'admin/users',
      permission: 'users.read',
      icon: Icons.people_outline,
    ),
    _AdminDestination(
      titleAr: 'الإشعارات',
      titleEn: 'Notifications',
      endpoint: 'admin/notifications',
      permission: 'notifications.read',
      icon: Icons.notifications_none,
    ),
    _AdminDestination(
      titleAr: 'الأجهزة',
      titleEn: 'Devices',
      endpoint: 'admin/devices',
      permission: 'devices.read',
      icon: Icons.devices_other,
    ),
    _AdminDestination(
      titleAr: 'الإصدارات',
      titleEn: 'Releases',
      endpoint: 'admin/releases',
      permission: 'releases.read',
      icon: Icons.system_update_alt,
    ),
    _AdminDestination(
      titleAr: 'إعدادات النظام',
      titleEn: 'Runtime settings',
      endpoint: 'admin/runtime-config',
      permission: 'config.read',
      icon: Icons.tune,
    ),
    _AdminDestination(
      titleAr: 'إعدادات التطبيق',
      titleEn: 'App configuration',
      endpoint: 'admin/app-config',
      permission: 'config.read',
      icon: Icons.settings_applications_outlined,
    ),
    _AdminDestination(
      titleAr: 'المشرفون',
      titleEn: 'Administrators',
      endpoint: 'admin/administrators',
      permission: 'admins.read',
      icon: Icons.admin_panel_settings_outlined,
    ),
    _AdminDestination(
      titleAr: 'سجل العمليات',
      titleEn: 'Audit log',
      endpoint: 'admin/audit-logs',
      permission: 'audit.read',
      icon: Icons.history,
    ),
    _AdminDestination(
      titleAr: 'الإعدادات',
      titleEn: 'Settings',
      endpoint: 'local/settings',
      permission: 'local.settings',
      icon: Icons.settings_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    // Keep the three primary mobile destinations present for every
    // administrator. Sections without a grant render an access-denied state;
    // their requests are still blocked by the client and server.
    const primaryEndpoints = {
      'admin/overview',
      'admin/users',
      'admin/notifications',
    };
    final visible = _destinations
        .where((item) =>
            item.endpoint == 'local/settings' ||
            primaryEndpoints.contains(item.endpoint) ||
            state.can(item.permission))
        .toList();

    if (visible.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('RAVEN23 ADMIN')),
        body: Center(
          child: Text(
            adminText(
              context,
              'لا توجد صلاحيات إدارية مرتبطة بهذا الحساب.',
              'No administrative permissions are assigned to this account.',
            ),
          ),
        ),
      );
    }

    final index =
        _selectedIndex >= visible.length ? visible.length - 1 : _selectedIndex;
    final selected = visible[index];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final primary = visible.where((item) => const {
          'admin/overview', 'admin/users', 'admin/notifications', 'admin/releases',
        }.contains(item.endpoint)).toList();
    final moreSelected =
        !primary.any((item) => item.endpoint == selected.endpoint);
    final mobileIndex =
        moreSelected ? primary.length : primary.indexWhere((item) => item.endpoint == selected.endpoint);

    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              width: 304,
              backgroundColor: _page,
              child: SafeArea(
                child: _AdminNavigationPanel(
                  destinations: visible,
                  session: state.session,
                  selectedEndpoint: selected.endpoint,
                  onDestinationSelected: (destination) {
                    final destinationIndex = visible.indexOf(destination);
                    if (destinationIndex >= 0) {
                      setState(() => _selectedIndex = destinationIndex);
                    }
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ),
      appBar: AppBar(
        leading: wide
            ? null
            : Builder(
                builder: (drawerContext) => IconButton(
                  tooltip: adminText(context, 'القائمة الجانبية', 'Open navigation'),
                  onPressed: () => Scaffold.of(drawerContext).openDrawer(),
                  icon: const Icon(Icons.menu_rounded),
                ),
              ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'R23',
                style: TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'RAVEN23 ADMIN',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: adminText(context, 'الإعدادات', 'Settings'),
            onPressed: () {
              final settingsIndex =
                  visible.indexWhere((item) => item.endpoint == 'local/settings');
              if (settingsIndex >= 0) {
                setState(() => _selectedIndex = settingsIndex);
              }
            },
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 276,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: _surface,
                  border: BorderDirectional(
                    end: BorderSide(color: _outline),
                  ),
                ),
                child: SafeArea(
                  child: _AdminNavigationPanel(
                    destinations: visible,
                    session: state.session,
                    selectedEndpoint: selected.endpoint,
                    onDestinationSelected: (destination) {
                      final destinationIndex = visible.indexOf(destination);
                      if (destinationIndex >= 0) {
                        setState(() => _selectedIndex = destinationIndex);
                      }
                    },
                  ),
                ),
              ),
            ),
          Expanded(
            child: selected.endpoint == 'local/settings'
                ? const _AdminSettingsPage()
                : _AdminResourcePage(
                    key: ValueKey(selected.endpoint),
                    title: _label(context, selected),
                    endpoint: selected.endpoint,
                    permission: selected.permission,
                    isOverview: selected.endpoint == 'admin/overview',
                  ),
          ),
        ],
      ),
      bottomNavigationBar: wide || primary.isEmpty
          ? null
          : NavigationBar(
              selectedIndex: mobileIndex.clamp(0, primary.length),
              onDestinationSelected: (value) {
                if (value == primary.length) {
                  _showMoreNavigation(context, visible);
                } else {
                  final destinationIndex = visible.indexOf(primary[value]);
                  if (destinationIndex >= 0) {
                    setState(() => _selectedIndex = destinationIndex);
                  }
                }
              },
              destinations: [
                for (final item in primary)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.icon, color: _accent),
                    label: _label(context, item),
                  ),
                NavigationDestination(
                  icon: const Icon(Icons.grid_view_rounded),
                  selectedIcon: const Icon(Icons.grid_view_rounded, color: _accent),
                  label: adminText(context, 'المزيد', 'More'),
                ),
              ],
            ),
    );
  }

  void _showMoreNavigation(
    BuildContext context,
    List<_AdminDestination> visible,
  ) {
    final extras = visible.where((item) => !const {
      'admin/overview',
      'admin/users',
      'admin/notifications',
      'admin/releases',
    }.contains(item.endpoint)).toList();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in extras)
                ListTile(
                  leading: Icon(item.icon, color: _accent),
                  title: Text(_label(sheetContext, item)),
                  onTap: () {
                    final destinationIndex = visible.indexOf(item);
                    if (destinationIndex >= 0) {
                      setState(() => _selectedIndex = destinationIndex);
                    }
                    Navigator.of(sheetContext).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _label(BuildContext context, _AdminDestination item) =>
      adminText(context, item.titleAr, item.titleEn);
}



class _AdminNavigationPanel extends StatelessWidget {
  const _AdminNavigationPanel({
    required this.destinations,
    required this.session,
    required this.selectedEndpoint,
    required this.onDestinationSelected,
  });

  final List<_AdminDestination> destinations;
  final AdminSession? session;
  final String selectedEndpoint;
  final ValueChanged<_AdminDestination> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0x22FF0000),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x66FF0000)),
                    ),
                    child: const Text(
                      'R23',
                      style: TextStyle(
                        color: _accent,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'RAVEN23',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          adminText(context, 'لوحة الإدارة', 'ADMIN CONTROL PANEL'),
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _raised,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _outline),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 21,
                      backgroundColor: Color(0x22FF0000),
                      child: Icon(
                        Icons.admin_panel_settings_outlined,
                        color: _accent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            session?.displayName.isNotEmpty == true
                                ? session!.displayName
                                : adminText(context, 'مشرف', 'Administrator'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            session?.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            (session?.role ?? 'administrator').toUpperCase(),
                            style: const TextStyle(
                              color: _accent,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(22, 2, 18, 10),
          child: Row(
            children: [
              Text(
                adminText(context, 'التنقل', 'NAVIGATION'),
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: Divider(color: _outline, height: 1)),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 14),
            children: [
              for (final destination in destinations)
                _destinationTile(context, destination),
            ],
          ),
        ),
        const Divider(height: 1, color: _outline),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 18),
          child: Row(
            children: [
              const Icon(Icons.lock_outline_rounded, color: _muted, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  adminText(
                    context,
                    'جلسة إدارة محمية',
                    'PROTECTED ADMIN SESSION',
                  ),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.55,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Color(0xFF36C982),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _destinationTile(
    BuildContext context,
    _AdminDestination destination,
  ) {
    final selected = destination.endpoint == selectedEndpoint;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? const Color(0x22FF0000) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onDestinationSelected(destination),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? const Color(0x66FF0000) : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  destination.icon,
                  size: 21,
                  color: selected ? _accent : _muted,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    adminText(
                      context,
                      destination.titleAr,
                      destination.titleEn,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFFE0E0E0),
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
                if (selected)
                  Container(
                    width: 6,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _accent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminSettingsPage extends StatelessWidget {
  const _AdminSettingsPage();

  Future<void> _confirmLogout(BuildContext context, AdminAppController state) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout, color: _accent),
        title: Text(adminText(dialogContext, 'تسجيل الخروج من لوحة الإدارة؟', 'Sign out of ADMIN?')),
        content: Text(adminText(
          dialogContext,
          'سيتم إنهاء جلسة الإدارة الحالية وإزالة رمز الجلسة المحفوظ من هذا الجهاز. لن يتأثر حساب RAVEN23 الأساسي.',
          'This ends the administrator session and removes its saved token from this device. Your main RAVEN23 account is not affected.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'البقاء', 'Stay signed in')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تسجيل الخروج', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await state.logout();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final session = state.session;
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = constraints.maxWidth >= 700 ? 22.0 : 12.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(margin, 14, margin, 24),
          children: [
            Text(adminText(context, 'الإعدادات', 'Settings'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(adminText(context, 'إدارة تفضيلات التطبيق والجلسة الإدارية.', 'Manage app preferences and your administrator session.'),
                style: const TextStyle(color: _muted)),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const CircleAvatar(radius: 25, backgroundColor: _raised,
                        child: Icon(Icons.admin_panel_settings_outlined, color: _accent)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(session?.displayName ?? 'Administrator',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 8),
                          Text(session?.email ?? '', style: const TextStyle(color: _muted)),
                          const SizedBox(height: 8),
                          Text(session?.role.toUpperCase() ?? '',
                              style: const TextStyle(color: _accent, fontWeight: FontWeight.w800, fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.language, color: _accent),
                    title: Text(adminText(context, 'لغة التطبيق', 'App language')),
                    subtitle: Text(state.locale.languageCode == 'ar' ? 'العربية' : 'English'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: state.isBusy ? null : state.toggleLocale,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.verified_user_outlined, color: _accent),
                    title: Text(adminText(context, 'نوع الجلسة', 'Session type')),
                    subtitle: Text(adminText(context,
                      'جلسة إدارة مستقلة عن جلسة تطبيق RAVEN23 الأساسية.',
                      'An administrator session separate from the main RAVEN23 app session.',
                    )),
                  ),
                ],
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(adminText(context, 'حول RAVEN23 ADMIN', 'About RAVEN23 ADMIN'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    const Text('RAVEN23 ADMIN',
                        style: TextStyle(color: _accent, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(adminText(context,
                      'واجهة إدارة خاصة. لا يوجد تسجيل عام، وكل العمليات الحساسة يعاد التحقق من صلاحياتها في الخادم.',
                      'Private administration client. Public registration is disabled and sensitive actions are authorized by the server.',
                    ), style: const TextStyle(color: _muted, height: 1.45)),
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFFF7777)),
                title: Text(adminText(context, 'تسجيل الخروج', 'Sign out')),
                subtitle: Text(adminText(context,
                  'سيظهر تأكيد قبل إنهاء جلسة الإدارة.',
                  'A confirmation is required before ending the admin session.',
                )),
                trailing: const Icon(Icons.chevron_right),
                onTap: state.isBusy ? null : () => _confirmLogout(context, state),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AdminResourcePage extends StatefulWidget {
  const _AdminResourcePage({
    required this.title,
    required this.endpoint,
    required this.permission,
    this.isOverview = false,
    super.key,
  });

  final String title;
  final String endpoint;
  final String permission;
  final bool isOverview;

  @override
  State<_AdminResourcePage> createState() => _AdminResourcePageState();
}

class _AdminResourcePageState extends State<_AdminResourcePage> {
  late Future<dynamic> _future;
  final TextEditingController _administratorEmail = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _releaseVersion = TextEditingController();
  final TextEditingController _releaseBuild = TextEditingController();
  final TextEditingController _releaseMinimumBuild = TextEditingController();
  final TextEditingController _releaseGraceHours = TextEditingController(text: '168');
  final TextEditingController _releaseUrl = TextEditingController();
  final TextEditingController _releaseNotes = TextEditingController();
  final Set<String> _administratorPermissions = {'dashboard.read'};
  String _searchQuery = '';
  String _userStatusFilter = 'all';
  int _userPage = 1;
  bool _grantingAdministrator = false;
  bool _creatingRelease = false;
  bool _forceUpdate = false;
  String _releasePlatform = 'android';

  static const _grantablePermissions = <String>[
    'dashboard.read',
    'users.read',
    'users.suspend',
    'users.restore',
    'users.sessions.revoke',
    'users.subscription.manage',
    'users.warn',
    'users.delete',
    'devices.read',
    'devices.block',
    'devices.restore',
    'devices.delete',
    'notifications.read',
    'notifications.publish',
    'notifications.push',
    'notifications.delete',
    'releases.read',
    'releases.publish',
    'releases.block',
    'releases.restore',
    'releases.delete',
    'config.read',
    'config.write',
    'config.publish',
    'system.maintenance',
    'admins.read',
    'admins.invite',
    'admins.update_permissions',
    'admins.revoke',
    'audit.read',
  ];

  @override
  void dispose() {
    _administratorEmail.dispose();
    _searchController.dispose();
    _releaseVersion.dispose();
    _releaseBuild.dispose();
    _releaseMinimumBuild.dispose();
    _releaseGraceHours.dispose();
    _releaseUrl.dispose();
    _releaseNotes.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<dynamic> _load() {
    final query = <String, dynamic>{
      if (_searchQuery.isNotEmpty &&
          (widget.endpoint == 'admin/users' || widget.endpoint == 'admin/audit-logs'))
        'q': _searchQuery,
      if (widget.endpoint == 'admin/users') 'per_page': 25,
      if (widget.endpoint == 'admin/users') 'page': _userPage,
      if (widget.endpoint == 'admin/users') 'status': _userStatusFilter,
    };
    return context.read<AdminAppController>().loadResource(
          widget.endpoint,
          permission: widget.permission,
          query: query.isEmpty ? null : query,
        );
  }

  void _applySearch() {
    setState(() {
      _searchQuery = _searchController.text.trim();
      _userPage = 1;
      _future = _load();
    });
  }

  Future<void> _refresh() async {
    final refreshFuture = _load();
    setState(() {
      _future = refreshFuture;
    });
    try {
      await refreshFuture;
    } catch (_) {
      // The FutureBuilder renders the error state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final allowed = state.can(widget.permission);
    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = constraints.maxWidth >= 700 ? 28.0 : 16.0;
        return RefreshIndicator(
          onRefresh: _refresh,
          color: _accent,
          child: ListView(
            key: const ValueKey('admin-resource-page-scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(margin, 22, margin, 36),
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.isOverview
                    ? adminText(context, 'حالة منظومة RAVEN23', 'RAVEN23 system overview')
                    : adminText(context, 'بيانات مباشرة من واجهة الإدارة', 'Live data from the admin API'),
                style: const TextStyle(color: _muted),
              ),
              const SizedBox(height: 20),
              if (widget.endpoint == 'admin/users' ||
                  widget.endpoint == 'admin/audit-logs')
                _searchCard(context),
              if (widget.endpoint == 'admin/administrators' &&
                  state.can('admins.invite'))
                _administratorGrantCard(context, state),
              if (widget.endpoint == 'admin/releases' &&
                  state.can('releases.publish'))
                _releaseDraftCard(context, state),
              if (widget.endpoint == 'admin/notifications' &&
                  state.can('notifications.publish'))
                _AnnouncementComposer(
                  controller: state,
                  onPublished: _refresh,
                ),
              if (!allowed)
                _EmptyState(
                  icon: Icons.lock_outline,
                  title: adminText(context, 'الوصول غير مصرح', 'Access not granted'),
                  detail: adminText(
                    context,
                    'لا يمتلك حساب الإدارة الصلاحية المطلوبة لهذا القسم.',
                    'This administrator does not have permission to view this section.',
                  ),
                )
              else
                FutureBuilder<dynamic>(
                  key: ObjectKey(_future),
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(
                          child: CircularProgressIndicator(color: _accent),
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      final error = snapshot.error;
                      final missing = error is AdminApiException &&
                          (error.statusCode == 404 || error.statusCode == 501);
                      return _EmptyState(
                        icon: missing
                            ? Icons.construction_outlined
                            : Icons.cloud_off_outlined,
                        title: missing
                            ? adminText(context, 'واجهة الإدارة غير جاهزة', 'Admin API not ready')
                            : adminText(context, 'تعذر تحميل البيانات', 'Could not load data'),
                        detail: missing
                            ? adminText(
                                context,
                                'هذا القسم يحتاج إلى تنفيذ واجهة الإدارة المقابلة في الباك إند. لا يتم عرض بيانات تجريبية.',
                                'The matching backend endpoint has not been implemented. No sample data is shown.',
                              )
                            : error.toString(),
                      );
                    }
                    return _renderData(snapshot.data);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _searchCard(BuildContext context) {
    final label = widget.endpoint == 'admin/users'
        ? adminText(context, 'ابحث بالاسم أو البريد أو اسم المستخدم', 'Search name, email or username')
        : adminText(context, 'ابحث بنوع العملية أو البريد', 'Search event or email');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textDirection: TextDirection.ltr,
                    onSubmitted: (_) => _applySearch(),
                    decoration: InputDecoration(
                      hintText: label,
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: adminText(context, 'بحث', 'Search'),
                  onPressed: _applySearch,
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
            if (widget.endpoint == 'admin/users') ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _userStatusFilter,
                decoration: InputDecoration(
                  labelText: adminText(context, 'تصفية الحسابات', 'Filter accounts'),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(adminText(context, 'كل الحسابات', 'All accounts'))),
                  DropdownMenuItem(value: 'active', child: Text(adminText(context, 'نشطة', 'Active'))),
                  DropdownMenuItem(value: 'suspended', child: Text(adminText(context, 'معلّقة', 'Suspended'))),
                  DropdownMenuItem(value: 'verified', child: Text(adminText(context, 'موثقة', 'Verified'))),
                  DropdownMenuItem(value: 'unverified', child: Text(adminText(context, 'غير موثقة', 'Unverified'))),
                  DropdownMenuItem(value: 'guest', child: Text(adminText(context, 'ضيوف', 'Guests'))),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _userStatusFilter = value;
                    _userPage = 1;
                    _future = _load();
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _releaseDraftCard(BuildContext context, AdminAppController state) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(
                context,
                _releasePlatform == 'android_tv'
                    ? 'إضافة إصدار Android TV'
                    : 'إضافة إصدار Android',
                _releasePlatform == 'android_tv'
                    ? 'Add Android TV release'
                    : 'Add Android release',
              ),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'يُحفظ الإصدار كمسودة أولًا. النشر والحظر والاستعادة إجراءات منفصلة ومدققة.',
                'A release is saved as a draft first. Publish, block and restore are separate audited actions.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _releasePlatform,
              decoration: InputDecoration(
                labelText: adminText(context, 'المنصة', 'Platform'),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'android',
                  child: Text('Android'),
                ),
                DropdownMenuItem(
                  value: 'android_tv',
                  child: Text('Android TV'),
                ),
              ],
              onChanged: _creatingRelease
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _releasePlatform = value);
                      }
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseVersion,
              enabled: !_creatingRelease,
              decoration: InputDecoration(
                labelText: adminText(context, 'رقم الإصدار', 'Version'),
                hintText: '1.0.0',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseBuild,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'رقم البناء', 'Build number'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseMinimumBuild,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'أقل بناء مدعوم (اختياري)', 'Minimum supported build (optional)'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseGraceHours,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'مهلة التحديث الإجباري بالساعات', 'Grace period before mandatory update (hours)'),
                helperText: adminText(context, '168 = سبعة أيام، 72 = ثلاثة أيام، 0 = فوري عند النشر.', '168 = 7 days, 72 = 3 days, 0 = immediate on publish.'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseUrl,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: adminText(context, 'رابط APK آمن HTTPS', 'HTTPS APK download URL'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _releaseNotes,
              enabled: !_creatingRelease,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: adminText(context, 'ملاحظات الإصدار', 'Release notes'),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _forceUpdate,
              onChanged: _creatingRelease
                  ? null
                  : (value) => setState(() => _forceUpdate = value ?? false),
              title: Text(
                adminText(context, 'يتطلب تحديثًا إجباريًا', 'Mark as a mandatory update'),
              ),
            ),
            FilledButton.icon(
              onPressed: _creatingRelease ? null : () => _submitRelease(context, state),
              icon: _creatingRelease
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.add),
              label: Text(adminText(context, 'حفظ كمسودة', 'Save draft')),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitRelease(
    BuildContext context,
    AdminAppController state,
  ) async {
    final buildNumber = int.tryParse(_releaseBuild.text.trim());
    final minimumText = _releaseMinimumBuild.text.trim();
    final minimumBuild = minimumText.isEmpty ? null : int.tryParse(minimumText);
    final graceText = _releaseGraceHours.text.trim();
    final graceHours = graceText.isEmpty ? 168 : int.tryParse(graceText);
    final downloadUri = Uri.tryParse(_releaseUrl.text.trim());
    final secureDownloadUrl = downloadUri != null &&
        downloadUri.scheme == 'https' &&
        downloadUri.host.isNotEmpty &&
        downloadUri.userInfo.isEmpty;
    if (_releaseVersion.text.trim().isEmpty ||
        buildNumber == null ||
        buildNumber < 1 ||
        (minimumText.isNotEmpty &&
            (minimumBuild == null || minimumBuild < 1 || minimumBuild > buildNumber)) ||
        graceHours == null ||
        graceHours < 0 ||
        graceHours > 2160 ||
        !secureDownloadUrl) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            adminText(
              context,
              'أدخل رقم إصدار ورقم بناء صحيحًا ورابط HTTPS.',
              'Enter a version, valid build number and HTTPS download URL.',
            ),
          ),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(
      context,
      'حُفظ الإصدار كمسودة.',
      'Release saved as a draft.',
    );
    setState(() => _creatingRelease = true);
    try {
      await state.createRelease(
        platform: _releasePlatform,
        version: _releaseVersion.text,
        buildNumber: buildNumber,
        minimumSupportedBuild: minimumBuild,
        gracePeriodHours: graceHours,
        downloadUrl: _releaseUrl.text,
        releaseNotes: _releaseNotes.text,
        forceUpdate: _forceUpdate,
      );
      _releaseVersion.clear();
      _releaseBuild.clear();
      _releaseMinimumBuild.clear();
      _releaseGraceHours.text = '168';
      _releasePlatform = 'android';
      _releaseUrl.clear();
      _releaseNotes.clear();
      _forceUpdate = false;
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      await _refresh();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _creatingRelease = false);
    }
  }

  Widget _recordCard(BuildContext context, Map<dynamic, dynamic> item) {
    Widget? trailing;
    final controller = context.read<AdminAppController>();
    assert(() {
      if (widget.endpoint == 'admin/releases' ||
          widget.endpoint == 'admin/administrators') {
        debugPrint(
          'ADMIN_CARD endpoint=${widget.endpoint} id=${item['id']} '
          'status=${item['status']} role=${item['role']} '
          'publish=${controller.can('releases.publish')} '
          'editPermissions=${controller.can('admins.update_permissions')} '
          'revoke=${controller.can('admins.revoke')}',
        );
      }
      return true;
    }());
    if (widget.endpoint == 'admin/administrators') {
      final membershipId = item['id']?.toString() ?? '';
      final isDelegatedMembership = membershipId.isNotEmpty &&
          item['role']?.toString() != 'owner' &&
          membershipId != controller.session?.id;
      final actions = <Widget>[
        if (isDelegatedMembership &&
            controller.can('admins.update_permissions'))
          IconButton(
            tooltip: adminText(context, 'تعديل الصلاحيات', 'Edit permissions'),
            onPressed: () => _editAdministratorPermissions(context, item),
            icon: const Icon(Icons.tune),
          ),
        if (isDelegatedMembership && controller.can('admins.revoke'))
          IconButton(
            tooltip: adminText(context, 'إلغاء الصلاحية', 'Revoke access'),
            onPressed: () => _confirmRevokeAdministrator(context, item),
            icon: const Icon(Icons.person_remove_alt_1_outlined),
          ),
      ];
      if (actions.isNotEmpty) {
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: actions,
        );
      }
    } else if (widget.endpoint == 'admin/devices') {
      final deviceId = item['device_id']?.toString() ?? '';
      final blocked = item['access_status']?.toString() == 'blocked';
      final canBlock = controller.can('devices.block');
      final canRestore = controller.can('devices.restore');
      if (deviceId.isNotEmpty && blocked && canRestore) {
        trailing = IconButton(
          tooltip: adminText(context, 'فك حظر الجهاز', 'Restore device'),
          onPressed: () => _changeDeviceAccess(item, 'restore'),
          icon: const Icon(Icons.lock_open_outlined),
        );
      } else if (deviceId.isNotEmpty && !blocked && canBlock) {
        trailing = IconButton(
          tooltip: adminText(context, 'حظر الجهاز', 'Block device'),
          onPressed: () => _changeDeviceAccess(item, 'block'),
          icon: const Icon(Icons.block_outlined, color: Color(0xFFFF7777)),
        );
      }
    } else if (widget.endpoint == 'admin/releases') {
      final canEdit = controller.can('releases.publish');
      final canDelete = controller.can('releases.delete');
      final editButton = canEdit
          ? IconButton(
              tooltip: adminText(context, 'تعديل الإصدار', 'Edit release'),
              onPressed: () => _editRelease(context, item),
              icon: const Icon(Icons.edit_outlined),
            )
          : null;
      final statusButton = _releaseActionButton(context, item, controller);
      final deleteButton = canDelete
          ? IconButton(
              tooltip: adminText(context, 'حذف الإصدار', 'Delete release'),
              onPressed: () => _confirmDeleteRelease(context, item, controller),
              icon: const Icon(Icons.delete_outline, color: Color(0xFFFF7777)),
            )
          : null;
      assert(() {
        debugPrint(
          'ADMIN_RELEASE_ACTION page=${identityHashCode(this)} '
          'id=${item['id']} status=${item['status']} '
          'canEdit=$canEdit canDelete=$canDelete '
          'editButton=${editButton != null} '
          'statusButton=${statusButton != null} '
          'deleteButton=${deleteButton != null}',
        );
        return true;
      }());
      final actions = [
        if (editButton != null) editButton,
        if (statusButton != null) statusButton,
        if (deleteButton != null) deleteButton,
      ];
      trailing = actions.isEmpty
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: actions);
    }

    final deviceName = item['device_name']?.toString().trim() ?? '';
    final deviceIdentifier = item['device_id']?.toString() ?? '';
    final deviceStatus = item['access_status']?.toString() == 'blocked'
        ? adminText(context, 'محظور', 'Blocked')
        : adminText(context, 'نشط', 'Active');
    final devicePlatform = item['platform']?.toString() ?? '';
    final stableIdentityAvailable = item['stable_identity_available'] == true;
    final deviceIdentityStatus = stableIdentityAvailable
        ? adminText(context, 'بصمة ثابتة', 'Stable identity')
        : adminText(context, 'UUID التثبيت فقط', 'Install UUID only');
    final linkedAccounts = item['linked_accounts']?.toString() ?? '0';
    final lastSeen = item['last_seen_at']?.toString() ?? '';
    final title = widget.endpoint == 'admin/devices'
        ? '${deviceName.isNotEmpty ? deviceName : 'Device'} • $deviceIdentifier'
        : widget.endpoint == 'admin/users'
        ? (item['name']?.toString().isNotEmpty == true
            ? '${item['name']}  •  ${item['email'] ?? ''}'
            : _firstField(item, const ['email', 'id']))
        : widget.endpoint == 'admin/notifications'
            ? '${item['notification_type'] ?? 'Notification'}  •  ${item['user_email'] ?? ''}'
            : widget.endpoint == 'admin/audit-logs'
                ? '${item['event'] ?? 'Event'}  •  ${item['actor'] ?? ''}'
                : _firstField(item, const [
                    'display_name',
                    'name',
                    'title',
                    'email',
                    'version',
                    'event',
                    'id',
                  ]);
    final subtitle = widget.endpoint == 'admin/devices'
        ? '$deviceStatus • $devicePlatform • $deviceIdentityStatus • ${adminText(context, 'الحسابات المرتبطة', 'linked accounts')}: $linkedAccounts • $lastSeen'
        : widget.endpoint == 'admin/users'
        ? '${item['status'] ?? ''}  •  ${item['provider'] ?? ''}  •  ${adminText(context, 'الأجهزة', 'devices')}: ${item['devices_count'] ?? 0}'
        : widget.endpoint == 'admin/notifications'
            ? '${item['status'] ?? ''}  •  ${adminText(context, 'المحاولات', 'attempts')}: ${item['attempts'] ?? 0}  •  ${item['created_at'] ?? ''}'
            : widget.endpoint == 'admin/audit-logs'
                ? '${item['subject'] ?? ''}  •  ${item['created_at'] ?? ''}'
                : _firstField(item, const [
                    'status',
                    'role',
                    'platform',
                    'value',
                    'last_seen_at',
                    'created_at',
                    'build_number',
                    'channel',
                    'last_error_type',
                  ]);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: const CircleAvatar(
            backgroundColor: _raised,
            child: Icon(Icons.circle, size: 10, color: _accent),
          ),
          title: InkWell(
            onTap: () => widget.endpoint == 'admin/users'
                ? _showUserDetails(context, item)
                : _showRecordDetails(context, item),
            child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          subtitle: InkWell(
            onTap: () => widget.endpoint == 'admin/users'
                ? _showUserDetails(context, item)
                : _showRecordDetails(context, item),
            child: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
          ),
          trailing: trailing,
        ),
      ),
    );
  }

  Future<void> _showUserDetails(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    try {
      final raw = await controller.loadResource(
        'admin/users/$id',
        permission: 'users.read',
      );
      dynamic data = raw;
      if (data is Map && data['data'] is Map) data = data['data'];
      if (data is Map && context.mounted) {
        _showRecordDetails(context, Map<dynamic, dynamic>.from(data));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  void _showRecordDetails(BuildContext context, Map<dynamic, dynamic> item) {
    final details = <MapEntry<String, String>>[];
    void add(String key, String label) {
      final value = item[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        details.add(MapEntry(label, value.toString()));
      }
    }
    if (widget.endpoint == 'admin/users') {
      add('id', 'ID');
      add('name', adminText(context, 'الاسم', 'Name'));
      add('email', 'Email');
      add('username', 'Username');
      add('status', adminText(context, 'حالة الحساب', 'Account state'));
      add('account_status', adminText(context, 'حالة الوصول', 'Access status'));
      add('suspension_reason', adminText(context, 'سبب التعليق', 'Suspension reason'));
      add('suspended_at', adminText(context, 'تاريخ التعليق', 'Suspended at'));
      add('provider', adminText(context, 'طريقة الدخول', 'Sign-in provider'));
      add('is_guest', adminText(context, 'حساب ضيف', 'Guest account'));
      add('is_verified', adminText(context, 'حساب موثق', 'Verified account'));
      add('is_admin', adminText(context, 'عضوية إدارية', 'Administrator account'));
      add('admin_role', adminText(context, 'الدور الإداري', 'Administrator role'));
      add('joined_at', adminText(context, 'تاريخ الانضمام', 'Joined'));
      add('last_seen_at', adminText(context, 'آخر ظهور', 'Last seen'));
      add('devices_count', adminText(context, 'الأجهزة المسجلة', 'Registered devices'));
      add('push_subscriptions_count', adminText(context, 'اشتراكات الإشعارات', 'Push subscriptions'));
      final wallet = item['wallet'];
      if (wallet is Map) {
        details.add(MapEntry(
          adminText(context, 'المحفظة', 'Wallet'),
          wallet.entries.map((entry) => '${entry.key}: ${entry.value}').join('\n'),
        ));
      }
      final entitlements = item['entitlements'];
      if (entitlements is List && entitlements.isNotEmpty) {
        details.add(MapEntry(
          adminText(context, 'الاستحقاقات', 'Entitlements'),
          entitlements.map((entry) => entry is Map
              ? entry.entries.map((field) => '${field.key}: ${field.value}').join(', ')
              : entry.toString()).join('\n\n'),
        ));
      }
    } else if (widget.endpoint == 'admin/notifications') {
      add('id', 'ID');
      if (item['title'] != null) {
        add('title', adminText(context, 'عنوان الإعلان', 'Announcement title'));
        add('body', adminText(context, 'المحتوى', 'Message'));
        add('category', adminText(context, 'التصنيف', 'Category'));
        add('status', adminText(context, 'الحالة', 'Status'));
        add('target_user_name', adminText(context, 'اسم المستخدم المستهدف', 'Target user'));
        add('target_user_email', adminText(context, 'بريد المستخدم المستهدف', 'Target user email'));
        add('published_at', adminText(context, 'تاريخ النشر', 'Published at'));
      } else {
        add('notification_type', adminText(context, 'نوع الإشعار', 'Notification type'));
        add('status', adminText(context, 'الحالة', 'Status'));
        add('user_name', adminText(context, 'المستخدم', 'User'));
        add('user_email', 'Email');
        add('attempts', adminText(context, 'عدد المحاولات', 'Attempts'));
        add('available_at', adminText(context, 'متاح منذ', 'Available at'));
        add('last_dispatched_at', adminText(context, 'آخر محاولة إرسال', 'Last dispatched'));
        add('sent_at', adminText(context, 'تاريخ الإرسال', 'Sent at'));
        add('last_error_type', adminText(context, 'نوع الخطأ', 'Error type'));
        add('created_at', adminText(context, 'تاريخ الإنشاء', 'Created'));
      }
    } else if (widget.endpoint == 'admin/audit-logs') {
      add('id', 'ID');
      add('event', adminText(context, 'العملية', 'Event'));
      add('actor', adminText(context, 'المنفّذ', 'Actor'));
      add('subject', adminText(context, 'المتأثر', 'Subject'));
      add('created_at', adminText(context, 'التاريخ', 'Date'));
      final metadata = item['metadata'];
      if (metadata is Map && metadata.isNotEmpty) {
        details.add(MapEntry(
          adminText(context, 'بيانات إضافية', 'Metadata'),
          metadata.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
        ));
      }
    } else if (widget.endpoint == 'admin/releases') {
      add('id', 'ID');
      add('platform', 'Platform');
      add('channel', 'Channel');
      add('version', 'Version');
      add('build_number', adminText(context, 'رقم البناء', 'Build number'));
      add('minimum_supported_build', adminText(context, 'أقل إصدار مدعوم', 'Minimum supported build'));
      add('status', adminText(context, 'الحالة', 'Status'));
      add('force_update', adminText(context, 'تحديث إجباري', 'Force update'));
      add('download_url', adminText(context, 'رابط التنزيل', 'Download URL'));
      add('release_notes', adminText(context, 'ملاحظات الإصدار', 'Release notes'));
      add('published_at', adminText(context, 'تاريخ النشر', 'Published at'));
    } else if (widget.endpoint == 'admin/administrators') {
      add('id', 'ID');
      add('display_name', adminText(context, 'الاسم', 'Name'));
      add('name', adminText(context, 'الاسم', 'Name'));
      add('email', 'Email');
      add('role', adminText(context, 'الدور', 'Role'));
      add('status', adminText(context, 'الحالة', 'Status'));
      final permissions = item['permissions'];
      if (permissions is List) {
        details.add(MapEntry(adminText(context, 'الصلاحيات', 'Permissions'), permissions.join(', ')));
      }
    } else {
      for (final entry in item.entries) {
        final value = entry.value;
        if (value != null && value is! Map && value is! List) {
          details.add(MapEntry(entry.key.toString(), value.toString()));
        }
      }
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                _firstField(item, const ['name', 'title', 'event', 'notification_type', 'version', 'email', 'id']),
                style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              for (final detail in details)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(detail.key, style: const TextStyle(color: _muted, fontSize: 12)),
                      const SizedBox(height: 8),
                      SelectableText(detail.value, style: const TextStyle(height: 1.45)),
                    ],
                  ),
                ),
              if (widget.endpoint == 'admin/notifications')
                const _Notice(
                  text: 'Published announcements appear in the RAVEN23 in-app inbox. They do not send push notifications; external push delivery remains disabled until a provider is enabled.',
                ),
              if (widget.endpoint == 'admin/users')
                _UserActionPanel(
                  item: item,
                  controller: context.read<AdminAppController>(),
                  onChanged: _refresh,
                ),

            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editAdministratorPermissions(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final membershipId = item['id']?.toString() ?? '';
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(
      context,
      'تم تحديث الصلاحيات.',
      'Permissions updated.',
    );
    final raw = item['permissions'];
    final selected = raw is List ? raw.whereType<String>().toSet() : <String>{};
    selected.retainAll(_grantablePermissions.toSet());
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل صلاحيات المشرف', 'Edit administrator permissions')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final permission in _grantablePermissions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(permission),
                      title: Text(permission, style: const TextStyle(fontSize: 13)),
                      onChanged: (checked) => setDialogState(() {
                        if (checked == true) {
                          selected.add(permission);
                        } else {
                          selected.remove(permission);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: selected.isEmpty ? null : () => Navigator.of(dialogContext).pop(selected),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (result == null || membershipId.isEmpty || !navigator.mounted) return;
    try {
      await controller.updateAdministratorPermissions(
        membershipId: membershipId,
        permissions: result.toList(),
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget? _releaseActionButton(
    BuildContext context,
    Map<dynamic, dynamic> item,
    AdminAppController controller,
  ) {
    final status = item['status']?.toString();
    final id = item['id']?.toString() ?? '';
    String? action;
    String? tooltip;
    IconData? icon;
    if (status == 'draft' && controller.can('releases.publish')) {
      action = 'publish';
      tooltip = adminText(context, 'نشر الإصدار', 'Publish release');
      icon = Icons.publish;
    } else if (status == 'published' && controller.can('releases.block')) {
      action = 'block';
      tooltip = adminText(context, 'حظر الإصدار', 'Block release');
      icon = Icons.block;
    } else if (status == 'blocked' && controller.can('releases.restore')) {
      action = 'restore';
      tooltip = adminText(context, 'استعادة الإصدار', 'Restore release');
      icon = Icons.restore;
    }
    if (action == null || id.isEmpty || icon == null) return null;
    return IconButton(
      tooltip: tooltip,
      onPressed: () => _runReleaseAction(context, controller, id, action!),
      icon: Icon(icon),
    );
  }

  Future<void> _editRelease(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final currentStatus = item['status']?.toString() ?? 'draft';
    final isPublished = currentStatus == 'published';
    final successMessage = adminText(context, 'تم تحديث بيانات الإصدار.', 'Release updated.');
    final version = TextEditingController(text: item['version']?.toString() ?? '');
    final build = TextEditingController(text: item['build_number']?.toString() ?? '');
    final minimum = TextEditingController(text: item['minimum_supported_build']?.toString() ?? '');
    final graceHours = TextEditingController(text: (item['grace_period_hours'] ?? 168).toString());
    final url = TextEditingController(text: item['download_url']?.toString() ?? '');
    final notes = TextEditingController(text: item['release_notes']?.toString() ?? '');
    String platform = item['platform']?.toString() ?? 'android';
    String channel = item['channel']?.toString() ?? 'stable';
    bool forceUpdate = item['force_update'] == true;
    bool isValidDraft() {
      final buildNumber = int.tryParse(build.text.trim());
      final minimumBuild = minimum.text.trim().isEmpty
          ? null
          : int.tryParse(minimum.text.trim());
      final grace = int.tryParse(graceHours.text.trim());
      final uri = Uri.tryParse(url.text.trim());
      return version.text.trim().isNotEmpty &&
          grace != null && grace >= 0 && grace <= 2160 &&
          buildNumber != null &&
          buildNumber > 0 &&
          (minimum.text.trim().isEmpty ||
              (minimumBuild != null &&
                  minimumBuild > 0 &&
                  minimumBuild <= buildNumber)) &&
          uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty;
    }
    final result = await _showDialogAndWaitForTransition<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل الإصدار', 'Edit release')),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isPublished)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x22F0B44D),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        adminText(
                          dialogContext,
                          'تنبيه: هذا الإصدار منشور ويؤثر في سياسة التحديث. سيُطبّق التعديل فور حفظه، مع الاحتفاظ بحالة النشر الحالية.',
                          'Warning: this release is published and affects update policy. Changes apply immediately while its published status is preserved.',
                        ),
                        style: const TextStyle(height: 1.4),
                      ),
                    ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: platform,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'المنصة', 'Platform')),
                    items: const [
                      DropdownMenuItem(value: 'android', child: Text('Android')),
                      DropdownMenuItem(value: 'android_tv', child: Text('Android TV')),
                    ],
                    onChanged: (value) => setDialogState(() => platform = value ?? 'android'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: channel,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'قناة الإصدار', 'Release channel')),
                    items: [
                      DropdownMenuItem(value: 'stable', child: Text(adminText(dialogContext, 'مستقر', 'Stable'))),
                      DropdownMenuItem(value: 'beta', child: Text('Beta')),
                    ],
                    onChanged: (value) => setDialogState(() => channel = value ?? 'stable'),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: version, onChanged: (_) => setDialogState(() {}), decoration: InputDecoration(labelText: adminText(dialogContext, 'رقم الإصدار', 'Version'))),
                  const SizedBox(height: 12),
                  TextField(controller: build, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'رقم البناء', 'Build number'))),
                  const SizedBox(height: 12),
                  TextField(controller: minimum, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'أقل بناء مدعوم (اختياري)', 'Minimum supported build (optional)'))),
                  const SizedBox(height: 12),
                  TextField(controller: graceHours, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.number, decoration: InputDecoration(labelText: adminText(dialogContext, 'مهلة التحديث الإجباري بالساعات', 'Grace period before mandatory update (hours)'), helperText: '0–2160')),
                  const SizedBox(height: 12),
                  TextField(controller: url, onChanged: (_) => setDialogState(() {}), keyboardType: TextInputType.url, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: adminText(dialogContext, 'رابط التنزيل HTTPS', 'HTTPS download URL'))),
                  const SizedBox(height: 12),
                  TextField(controller: notes, onChanged: (_) => setDialogState(() {}), minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: adminText(dialogContext, 'ملاحظات الإصدار', 'Release notes'))),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceUpdate,
                    onChanged: (value) => setDialogState(() => forceUpdate = value ?? false),
                    title: Text(adminText(dialogContext, 'تحديث إجباري', 'Mandatory update')),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: !isValidDraft()
                  ? null
                  : () {
                      final buildNumber = int.parse(build.text.trim());
                      final minimumBuild = minimum.text.trim().isEmpty
                          ? null
                          : int.parse(minimum.text.trim());
                      Navigator.of(dialogContext).pop({
                        'platform': platform,
                        'channel': channel,
                        'version': version.text.trim(),
                        'build_number': buildNumber,
                        'minimum_supported_build': minimumBuild,
                        'grace_period_hours': int.parse(graceHours.text.trim()),
                        'download_url': url.text.trim(),
                        'release_notes': notes.text,
                        'force_update': forceUpdate,
                      });
                    },
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ التعديلات', 'Save changes')),
            ),
          ],
        ),
      ),
    );
    version.dispose();
    build.dispose();
    minimum.dispose();
    graceHours.dispose();
    url.dispose();
    notes.dispose();
    if (result == null || !mounted) return;
    try {
      await controller.updateRelease(
        releaseId: id,
        platform: result['platform'] as String,
        channel: result['channel'] as String,
        version: result['version'] as String,
        buildNumber: result['build_number'] as int,
        minimumSupportedBuild: result['minimum_supported_build'] as int?,
        gracePeriodHours: result['grace_period_hours'] as int,
        downloadUrl: result['download_url'] as String,
        releaseNotes: result['release_notes'] as String,
        forceUpdate: result['force_update'] as bool,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _confirmDeleteRelease(
    BuildContext context,
    Map<dynamic, dynamic> item,
    AdminAppController controller,
  ) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final status = item['status']?.toString() ?? 'unknown';
    final version = item['version']?.toString() ?? id;
    final isPublished = status == 'published';
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'حذف الإصدار نهائياً؟', 'Permanently delete release?')),
        content: Text(adminText(
          dialogContext,
          isPublished
              ? 'الإصدار $version منشور حالياً. حذفه سيزيله من سياسة التحديث النشطة فوراً. سيُحفظ سجل تدقيق بالبيانات الأساسية للعملية. لا يمكن التراجع عن الحذف.'
              : 'سيُحذف الإصدار $version وحالته الحالية نهائياً. سيُحفظ سجل تدقيق بالبيانات الأساسية للعملية.',
          isPublished
              ? 'Release $version is currently published. Deleting it immediately removes it from active update policy. An audit snapshot of its key metadata is retained. This cannot be undone.'
              : 'Release $version and its current status will be permanently deleted. An audit snapshot of its key metadata is retained.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB83C3C)),
            child: Text(adminText(dialogContext, 'حذف نهائياً', 'Delete permanently')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.deleteRelease(id);
      if (!context.mounted || !messenger.mounted) return;
      await _refresh();
      if (!context.mounted || !messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم حذف الإصدار.', 'Release deleted.'))),
      );
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _runReleaseAction(
    BuildContext context,
    AdminAppController controller,
    String id,
    String action,
  ) async {
    final verb = switch (action) {
      'publish' => adminText(context, 'نشر', 'publish'),
      'block' => adminText(context, 'حظر', 'block'),
      _ => adminText(context, 'استعادة', 'restore'),
    };
    final successMessage = switch (action) {
      'publish' => adminText(context, 'تم نشر الإصدار.', 'Release published.'),
      'block' => adminText(context, 'تم حظر الإصدار.', 'Release blocked.'),
      _ => adminText(context, 'تمت استعادة الإصدار.', 'Release restored.'),
    };
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'تأكيد الإجراء', 'Confirm release action')),
        content: Text(adminText(
          dialogContext,
          'هل تريد بالتأكيد $verb هذا الإصدار؟ سيتم تسجيل الإجراء في سجل العمليات.',
          'Are you sure you want to $verb this release? The action will be recorded in the audit log.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تأكيد', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.updateReleaseStatus(id, action);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _administratorGrantCard(
    BuildContext context,
    AdminAppController state,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'منح صلاحية ADMIN لحساب موجود', 'Grant ADMIN access to an existing account'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'أدخل البريد الذي سجّل به المستخدم في RAVEN23. لن يتم إنشاء حساب أو كلمة مرور جديدة.',
                'Enter the email the user already uses in RAVEN23. No new account or password is created.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _administratorEmail,
              enabled: !_grantingAdministrator,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: adminText(context, 'بريد حساب RAVEN23', 'RAVEN23 account email'),
                prefixIcon: const Icon(Icons.alternate_email),
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                adminText(
                  context,
                  'الصلاحيات (${_administratorPermissions.length} محددة)',
                  'Permissions (${_administratorPermissions.length} selected)',
                ),
              ),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 10,
                     runSpacing: 8,
                    children: [
                      for (final permission in _grantablePermissions)
                        FilterChip(
                          label: Text(permission),
                          selected: _administratorPermissions.contains(permission),
                          onSelected: _grantingAdministrator
                              ? null
                              : (selected) {
                                  setState(() {
                                    if (selected) {
                                      _administratorPermissions.add(permission);
                                    } else {
                                      _administratorPermissions.remove(permission);
                                    }
                                  });
                                },
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _grantingAdministrator ||
                      _administratorEmail.text.trim().isEmpty ||
                      _administratorPermissions.isEmpty
                  ? null
                  : () => _grantAdministrator(context, state),
              icon: _grantingAdministrator
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.admin_panel_settings_outlined),
              label: Text(
                adminText(context, 'منح الصلاحيات', 'Grant permissions'),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _grantAdministrator(
    BuildContext context,
    AdminAppController state,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(
      context,
      'تم منح الصلاحيات للحساب الموجود.',
      'Administrator access was granted to the existing account.',
    );
    setState(() => _grantingAdministrator = true);
    try {
      await state.grantAdministrator(
        email: _administratorEmail.text,
        permissions: _administratorPermissions.toList(),
      );
      _administratorEmail.clear();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      await _refresh();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _grantingAdministrator = false);
    }
  }

  Widget _renderData(dynamic raw) {
    dynamic data = raw;
    if (data is Map && data['data'] != null) data = data['data'];

    final root = data is Map ? data : null;
    final announcements = root != null && root['announcements'] is List
        ? List<dynamic>.from(root['announcements'] as List)
        : <dynamic>[];
    assert(() {
      debugPrint(
        'ADMIN_RENDER endpoint=${widget.endpoint} page=${identityHashCode(this)} '
        'controller=${identityHashCode(context.read<AdminAppController>())} '
        'rawType=${raw.runtimeType} '
        'rawKeys=${raw is Map ? raw.keys.toList() : '-'} '
        'rootType=${root.runtimeType} '
        'rootKeys=${root?.keys.toList() ?? '-'} '
        'announcements=${announcements.length} '
        'summaryType=${root?['summary']?.runtimeType} '
        'itemsType=${root?['items']?.runtimeType}',
      );
      return true;
    }());
    final runtimeSettings = root != null && root['settings'] is Map
        ? Map<String, dynamic>.from(root['settings'] as Map)
        : null;
    final pagination = root != null && root['pagination'] is Map
        ? Map<dynamic, dynamic>.from(root['pagination'] as Map)
        : null;
    final notificationSummary = root != null && root['summary'] is Map
        ? root['summary'] as Map
        : const <dynamic, dynamic>{};
    final pushReady = root?['push_delivery_ready'] == true;
    final pushReadiness = root?['push_readiness'] is Map
        ? Map<String, dynamic>.from(root!['push_readiness'] as Map)
        : const <String, dynamic>{};
    final pushDispatchDriver =
        root?['push_dispatch_driver']?.toString() ?? 'database';
    final fcmSubscriptionCount = int.tryParse(
          notificationSummary['fcm_subscriptions']?.toString() ?? '',
        ) ??
        0;

    final metrics = root != null
        ? (root['metrics'] is Map
            ? root['metrics'] as Map
            : root['summary'] is Map
                ? root['summary'] as Map
                : null)
        : null;
    final metricEntries = metrics?.entries
            .where((entry) => entry.value is num)
            .toList() ??
        const [];
    final metricCards = metricEntries.isEmpty
        ? const <Widget>[]
        : <Widget>[
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final entry in metricEntries)
                  SizedBox(
                    width: ((MediaQuery.sizeOf(context).width - 52) / 2).clamp(132.0, 190.0),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _metricLabel(entry.key.toString()),
                              style: const TextStyle(color: _muted),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              entry.value.toString(),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ];

    if (data is Map && data['items'] is List) data = data['items'];
    if (data is Map && data['records'] is List) data = data['records'];

    if (widget.isOverview && metrics != null) {
      return _overviewDashboard(metrics, metricCards);
    }

    final pushController = context.read<AdminAppController>();
    final pushComposer =
        widget.endpoint == 'admin/notifications' &&
                pushController.can('notifications.push')
            ? _PushNotificationComposer(
                controller: pushController,
                pushReady: pushReady,
                pushReadiness: pushReadiness,
                fcmSubscriptions: fcmSubscriptionCount,
                dispatchDriver: pushDispatchDriver,
                onQueued: _refresh,
              )
            : null;

    if (widget.endpoint == 'admin/app-config' && root != null) {
      return _AppConfigEditor(
        data: Map<String, dynamic>.from(root),
        controller: context.read<AdminAppController>(),
        onSaved: _refresh,
      );
    }

    final runtimeEditor = runtimeSettings == null
        ? null
        : _RuntimeSettingsEditor(
            settings: runtimeSettings,
            controller: context.read<AdminAppController>(),
            onSaved: _refresh,
          );
    final announcementsView = announcements.isEmpty
        ? null
        : _announcementSection(announcements);
    assert(() {
      debugPrint(
        'ADMIN_BRANCH endpoint=${widget.endpoint} page=${identityHashCode(this)} '
        'controller=${identityHashCode(context.read<AdminAppController>())} '
        'dataType=${data.runtimeType} '
        'listLength=${data is List ? data.length : '-'} '
        'metrics=${metricCards.length} '
        'announcementView=${announcementsView != null} '
        'runtimeEditor=${runtimeEditor != null}',
      );
      return true;
    }());

    if (data is List && metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pushComposer != null) ...[
            pushComposer,
            const SizedBox(height: 18),
          ],
          ...metricCards,
          if (announcementsView != null) ...[
            const SizedBox(height: 18),
            announcementsView,
          ],
          const SizedBox(height: 18),
          if (data.isEmpty)
            _EmptyState(
              icon: Icons.inbox_outlined,
              title: adminText(context, 'لا توجد عناصر في قائمة الإرسال', 'No delivery queue items'),
              detail: adminText(context, 'لا توجد رسائل Push في قائمة الانتظار حاليًا.', 'There are no push delivery queue records at this time.'),
            ),
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
        ],
      );
    }

    if (metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (runtimeEditor != null) runtimeEditor,
          ...metricCards,
        ],
      );
    }

    if (data is List && data.isEmpty) {
      if (runtimeEditor != null || announcementsView != null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (runtimeEditor != null) runtimeEditor,
            if (announcementsView != null) announcementsView,
            _EmptyState(
              icon: Icons.inbox_outlined,
              title: adminText(context, 'لا توجد سجلات', 'No records'),
              detail: adminText(context, 'لم يُرجع الخادم أي سجلات إضافية لهذا القسم.', 'The server returned no additional records for this section.'),
            ),
          ],
        );
      }
      return _EmptyState(
        icon: Icons.inbox_outlined,
        title: adminText(context, 'لا توجد سجلات', 'No records'),
        detail: adminText(
          context,
          'لم يُرجع الخادم أي سجلات لهذا القسم.',
          'The server returned no records for this section.',
        ),
      );
    }

    if (data is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (runtimeEditor != null) runtimeEditor,
          if (announcementsView != null) announcementsView,
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
          if (pagination != null) _userPaginationFooter(pagination),
        ],
      );
    }

    if (runtimeEditor != null) return runtimeEditor;

    return _EmptyState(
      icon: Icons.verified_outlined,
      title: adminText(context, 'تم الاتصال بواجهة الإدارة', 'Connected to the admin API'),
      detail: adminText(
        context,
        'لم تُرجع الواجهة سجلات قابلة للعرض.',
        'The endpoint returned no displayable records.',
      ),
    );
  }

  Widget _announcementSection(List<dynamic> announcements) {
    final controller = context.read<AdminAppController>();
    assert(() {
      debugPrint(
        'ADMIN_ANNOUNCEMENT_SECTION page=${identityHashCode(this)} '
        'controller=${identityHashCode(controller)} '
        'count=${announcements.length} '
        'firstTitle=${announcements.isNotEmpty && announcements.first is Map ? announcements.first['title'] : '-'}',
      );
      return true;
    }());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          adminText(context, 'إعلانات صندوق RAVEN23 الداخلي', 'RAVEN23 in-app announcements'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        for (final value in announcements)
          if (value is Map) _announcementCard(value, controller),
      ],
    );
  }

  Widget _announcementCard(Map<dynamic, dynamic> item, AdminAppController controller) {
    final id = item['id']?.toString() ?? '';
    final target = item['target_user_email']?.toString();
    final canEdit = controller.can('notifications.publish');
    final canDelete = controller.can('notifications.delete');
    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: _raised,
          child: Icon(Icons.campaign_outlined, color: _accent),
        ),
        title: InkWell(
          onTap: () => _showRecordDetails(context, item),
          child: Text(
            item['title']?.toString() ??
                adminText(context, 'إعلان', 'Announcement'),
          ),
        ),
        subtitle: InkWell(
          onTap: () => _showRecordDetails(context, item),
          child: Text(
            [
              item['category']?.toString() ?? '',
              target == null || target.isEmpty
                  ? adminText(context, 'إعلان عام', 'Broadcast')
                  : target,
              item['published_at']?.toString() ?? '',
              item['body']?.toString() ?? '',
            ].where((value) => value.isNotEmpty).join(' • '),
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing: (canEdit || canDelete) && id.isNotEmpty
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canEdit)
                    IconButton(
                      tooltip: adminText(context, 'تعديل الإعلان', 'Edit announcement'),
                      onPressed: () => _editAnnouncement(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  if (canDelete)
                    IconButton(
                      tooltip: adminText(context, 'حذف الإعلان', 'Delete announcement'),
                      onPressed: () => _deleteAnnouncement(id),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              )
            : null,
      ),
    );
  }

  Future<void> _editAnnouncement(Map<dynamic, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(context, 'تم تحديث الإعلان.', 'Announcement updated.');
    final title = TextEditingController(text: item['title']?.toString() ?? '');
    final body = TextEditingController(text: item['body']?.toString() ?? '');
    String category = item['category']?.toString() ?? 'info';
    final result = await _showDialogAndWaitForTransition<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'تعديل الإعلان المنشور', 'Edit published announcement')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 160,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'العنوان', 'Title')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: body,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 5000,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'المحتوى', 'Message')),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: InputDecoration(labelText: adminText(dialogContext, 'التصنيف', 'Category')),
                    items: [
                      DropdownMenuItem(value: 'info', child: Text(adminText(dialogContext, 'معلومات', 'Information'))),
                      DropdownMenuItem(value: 'warning', child: Text(adminText(dialogContext, 'تحذير', 'Warning'))),
                      DropdownMenuItem(value: 'security', child: Text(adminText(dialogContext, 'أمان', 'Security'))),
                      DropdownMenuItem(value: 'update', child: Text(adminText(dialogContext, 'تحديث', 'Update'))),
                    ],
                    onChanged: (value) => setDialogState(() => category = value ?? 'info'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: title.text.trim().length < 2 || body.text.trim().length < 2
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'title': title.text.trim(),
                        'body': body.text.trim(),
                        'category': category,
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حفظ التعديلات', 'Save changes')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
    if (result == null || !mounted) return;
    try {
      await controller.updateAnnouncement(
        id,
        title: result['title']!,
        body: result['body']!,
        category: result['category']!,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Future<void> _deleteAnnouncement(String id) async {
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(context, 'تم حذف الإعلان.', 'Announcement deleted.');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'حذف الإعلان', 'Delete announcement')),
        content: Text(adminText(
          dialogContext,
          'سيُحذف الإعلان من صندوق المستخدمين. هذا لا يحذف سجلات تسليم Push.',
          'This removes the announcement from users’ in-app inboxes. It does not delete push-delivery records.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;
    try {
      await controller.deleteAnnouncement(id);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _userPaginationFooter(Map<dynamic, dynamic> pagination) {
    final page = int.tryParse(pagination['page']?.toString() ?? '') ?? _userPage;
    final lastPage = int.tryParse(pagination['last_page']?.toString() ?? '') ?? page;
    final total = int.tryParse(pagination['total']?.toString() ?? '') ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            IconButton(
              tooltip: adminText(context, 'الصفحة السابقة', 'Previous page'),
              onPressed: page <= 1 ? null : () => _changeUserPage(page - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                adminText(context, 'صفحة $page من $lastPage • $total حساب', 'Page $page of $lastPage • $total accounts'),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: adminText(context, 'الصفحة التالية', 'Next page'),
              onPressed: page >= lastPage ? null : () => _changeUserPage(page + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  void _changeUserPage(int page) {
    setState(() {
      _userPage = page;
      _future = _load();
    });
  }

  Widget _overviewDashboard(Map metrics, List<Widget> metricCards) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_surface, _raised],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _outline),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0x22FF0000),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.shield_moon_outlined, color: _accent, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adminText(context, 'مركز التحكم', 'Control center'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      adminText(context, 'ملخص تشغيلي مباشر لمنظومة RAVEN23.', 'A live operational summary of the RAVEN23 platform.'),
                      style: const TextStyle(color: _muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          adminText(context, 'مؤشرات النظام', 'System metrics'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        ...metricCards,
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.info_outline, color: _accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        adminText(
                          context,
                          'نطاق لوحة المعلومات',
                          'Dashboard scope',
                        ),
                        softWrap: true,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  adminText(
                    context,
                    'تعرض هذه اللوحة الأرقام التي يعيدها الخادم فقط. الإجراءات الحساسة تُنفذ من صفحاتها المخصصة وبصلاحيات مستقلة.',
                    'This dashboard displays server-returned metrics only. Sensitive actions run in their dedicated sections and require separate permissions.',
                  ),
                  style: const TextStyle(color: _muted, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }


  Future<void> _changeDeviceAccess(
    Map<dynamic, dynamic> item,
    String action,
  ) async {
    final deviceId = item['device_id']?.toString() ?? '';
    if (deviceId.isEmpty) return;

    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final blocking = action == 'block';
    final stableIdentityAvailable = item['stable_identity_available'] == true;
    String? reason;

    if (blocking) {
      final reasonController = TextEditingController();
      reason = await _showDialogAndWaitForTransition<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(
              adminText(dialogContext, 'حظر هذا الجهاز؟', 'Block this device?'),
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(adminText(
                    dialogContext,
                    stableIdentityAvailable
                        ? 'سيُمنع الجهاز عبر بصمته الثابتة، حتى عند تبديل الحساب أو إعادة تثبيت التطبيق، ما دامت هوية Android ثابتة.'
                        : 'هذا الجهاز لا يرسل بصمة ثابتة. سيمنع الحظر معرّف التثبيت الحالي فقط، وقد لا يستمر بعد مسح البيانات أو إعادة تثبيت التطبيق. اطلب تحديث التطبيق أولًا.',
                    stableIdentityAvailable
                        ? 'This device will be blocked by its stable fingerprint across account switches and ordinary app reinstalls, while the Android identity remains unchanged.'
                        : 'This device has no stable fingerprint. The block covers only its current installation UUID and may not survive app-data clearing or reinstall. Ask the user to update the app first.',
                  )),
                  const SizedBox(height: 14),
                  TextField(
                    controller: reasonController,
                    autofocus: true,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 500,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: adminText(
                        dialogContext,
                        'سبب الحظر',
                        'Block reason',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                onPressed: reasonController.text.trim().length < 2
                    ? null
                    : () => Navigator.of(dialogContext)
                        .pop(reasonController.text.trim()),
                style: FilledButton.styleFrom(backgroundColor: _accent),
                child: Text(
                  adminText(dialogContext, 'تأكيد الحظر', 'Confirm block'),
                ),
              ),
            ],
          ),
        ),
      );
      reasonController.dispose();
      if (reason == null || !mounted) return;
    } else {
      final confirmed = await _showDialogAndWaitForTransition<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(
            adminText(
              dialogContext,
              'استعادة هذا الجهاز؟',
              'Restore this device?',
            ),
          ),
          content: Text(adminText(
            dialogContext,
            'سيعود هذا الجهاز إلى الوصول المسموح به، بما في ذلك جلساته السابقة ما دامت صالحة.',
            'This device will regain access, including its existing sessions if they are still valid.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(
                adminText(dialogContext, 'فك الحظر', 'Restore device'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      await controller.updateDeviceAccessStatus(
        deviceId: deviceId,
        action: action,
        reason: reason,
      );
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(
          blocking
              ? adminText(context, 'تم حظر الجهاز.', 'Device blocked.')
              : adminText(context, 'تم فك حظر الجهاز.', 'Device restored.'),
        ),
      ));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _confirmRevokeAdministrator(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final membershipId = item['id']?.toString() ?? '';
    if (membershipId.isEmpty || item['role']?.toString() == 'owner') return;
    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final successMessage = adminText(context, 'تم إلغاء صلاحية المشرف.', 'Administrator access was revoked.');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          adminText(
            dialogContext,
            'إلغاء صلاحية المشرف؟',
            'Revoke administrator access?',
          ),
        ),
        content: Text(
          adminText(
            dialogContext,
            'سيتم إيقاف عضوية هذا الحساب وإلغاء جميع جلساته الإدارية الحالية.',
            'This disables the membership and revokes all of its active admin sessions.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'رجوع', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(
              adminText(dialogContext, 'إلغاء الصلاحية', 'Revoke'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !navigator.mounted) return;

    try {
      await controller.revokeAdministrator(membershipId);
      if (!mounted || !messenger.mounted) return;
      await _refresh();
      if (!mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  String _metricLabel(String key) {
    const labels = {
      'users': 'المستخدمون',
      'total_users': 'إجمالي المستخدمين',
      'verified_users': 'الحسابات الموثقة',
      'unverified_users': 'الحسابات غير الموثقة',
      'guest_users': 'حسابات الضيوف',
      'active_users': 'المستخدمون النشطون',
      'admins': 'المشرفون',
      'active_administrators': 'المشرفون النشطون',
      'active_sessions': 'الجلسات النشطة',
      'active_admin_sessions': 'جلسات الإدارة النشطة',
      'registered_devices': 'الأجهزة المسجلة',
      'push_subscriptions': 'اشتراكات الإشعارات',
      'notifications_pending': 'إشعارات قيد الانتظار',
      'notifications_failed': 'إشعارات فاشلة',
      'pending': 'قيد الانتظار',
      'processing': 'قيد المعالجة',
      'sent': 'تم الإرسال',
      'failed': 'فشل',
      'fcm_subscriptions': 'اشتراكات FCM',
      'onesignal_subscriptions': 'اشتراكات OneSignal',
      'releases': 'الإصدارات',
      'notifications': 'الإشعارات',
    };
    return labels[key] ?? key.replaceAll('_', ' ');
  }

  String _firstField(Map<dynamic, dynamic> item, List<String> keys) {
    for (final key in keys) {
      final value = item[key];
      if (value != null && value.toString().isNotEmpty) {
        return value.toString();
      }
    }
    return adminText(context, 'سجل إداري', 'Admin record');
  }
}


class _AnnouncementComposer extends StatefulWidget {
  const _AnnouncementComposer({
    required this.controller,
    required this.onPublished,
  });

  final AdminAppController controller;
  final Future<void> Function() onPublished;

  @override
  State<_AnnouncementComposer> createState() => _AnnouncementComposerState();
}

class _AnnouncementComposerState extends State<_AnnouncementComposer> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _category = 'info';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_title.text.trim().length < 2 || _body.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(adminText(context, 'أدخل عنوانًا ومحتوى صحيحين.', 'Enter a valid title and message.')),
      ));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final success = adminText(context, 'تم نشر الإعلان في صندوق RAVEN23 الداخلي.', 'The announcement was published to the RAVEN23 in-app inbox.');
    setState(() => _busy = true);
    try {
      await widget.controller.publishAnnouncement(
        title: _title.text,
        body: _body.text,
        category: _category,
      );
      _title.clear();
      _body.clear();
      await widget.onPublished();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (context.mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                adminText(context, 'نشر إعلان داخل التطبيق', 'Publish an in-app announcement'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                adminText(
                  context,
                  'سيظهر الإعلان في صندوق الإعلانات داخل RAVEN23. هذا لا يرسل إشعار Push إلى الهاتف.',
                  'The announcement appears in the RAVEN23 in-app inbox. This does not send a device push notification.',
                ),
                style: const TextStyle(color: _muted, height: 1.4),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _title,
                enabled: !_busy,
                maxLength: 160,
                decoration: InputDecoration(labelText: adminText(context, 'عنوان الإعلان', 'Announcement title')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                enabled: !_busy,
                minLines: 3,
                maxLines: 6,
                maxLength: 5000,
                decoration: InputDecoration(labelText: adminText(context, 'محتوى الإعلان', 'Announcement message')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(labelText: adminText(context, 'التصنيف', 'Category')),
                items: [
                  DropdownMenuItem(value: 'info', child: Text(adminText(context, 'معلومات', 'Information'))),
                  DropdownMenuItem(value: 'warning', child: Text(adminText(context, 'تحذير', 'Warning'))),
                  DropdownMenuItem(value: 'security', child: Text(adminText(context, 'أمان', 'Security'))),
                  DropdownMenuItem(value: 'update', child: Text(adminText(context, 'تحديث', 'Update'))),
                ],
                onChanged: _busy ? null : (value) => setState(() => _category = value ?? 'info'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _publish,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.campaign_outlined),
                label: Text(adminText(context, 'نشر الإعلان', 'Publish announcement')),
                style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
              ),
            ],
          ),
        ),
      );
}

class _PushNotificationComposer extends StatefulWidget {
  const _PushNotificationComposer({
    required this.controller,
    required this.pushReady,
    this.pushReadiness = const <String, dynamic>{},
    required this.fcmSubscriptions,
    required this.dispatchDriver,
    required this.onQueued,
  });

  final AdminAppController controller;
  final bool pushReady;
  final Map<String, dynamic> pushReadiness;
  final int fcmSubscriptions;
  final String dispatchDriver;
  final Future<void> Function() onQueued;

  @override
  State<_PushNotificationComposer> createState() =>
      _PushNotificationComposerState();
}

class _PushNotificationComposerState extends State<_PushNotificationComposer> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _targetEmail = TextEditingController();
  String _audience = 'all';
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _targetEmail.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_title.text.trim().length < 2 ||
        _title.text.trim().length > 100 ||
        _body.text.trim().length < 2 ||
        _body.text.trim().length > 1000 ||
        (_audience == 'user' &&
            !_targetEmail.text.trim().contains('@'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(adminText(
            context,
            'أكمل العنوان والمحتوى وبريد الحساب المستهدف بصورة صحيحة.',
            'Enter a valid title, message and target account email.',
          )),
        ),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final result = await widget.controller.sendPushNotification(
        title: _title.text,
        body: _body.text,
        audience: _audience,
        targetEmail: _audience == 'user' ? _targetEmail.text : null,
      );
      _title.clear();
      _body.clear();
      _targetEmail.clear();
      await widget.onQueued();
      if (!mounted || !messenger.mounted) return;
      final accounts = result['queued_accounts']?.toString() ?? '0';
      final devices = result['queued_devices']?.toString() ?? '0';
      final count = int.tryParse(devices) ?? 0;
      final message = count == 0
          ? adminText(
              context,
              'لم توجد أجهزة FCM نشطة لهذا الجمهور؛ لم يتم إنشاء عمليات تسليم.',
              'No active FCM subscriptions were found; no deliveries were queued.',
            )
          : adminText(
              context,
              'أُدرج الإشعار في طابور التسليم: $devices جهاز عبر $accounts حساب. هذا ليس إثبات وصول.',
              'Push queued for $devices devices across $accounts accounts. Queued is not proof of delivery.',
            );
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readinessLabel(String code, bool arabic) => switch (code) {
        'push_enabled' => arabic
            ? 'RAVEN23_PUSH_ENABLED غير مفعّل'
            : 'RAVEN23_PUSH_ENABLED is false',
        'provider_fcm' => arabic
            ? 'مزود الإشعارات ليس FCM'
            : 'Push provider is not FCM',
        'dispatch_driver_supported' => arabic
            ? 'مسار إرسال الإشعارات غير مدعوم'
            : 'Unsupported push dispatch driver',
        'service_account_json_present' => arabic
            ? 'بيانات Firebase Service Account غير موجودة'
            : 'Firebase Service Account JSON is missing',
        'service_account_json_valid' => arabic
            ? 'بيانات Firebase Service Account غير صالحة'
            : 'Firebase Service Account JSON is invalid',
        'project_id_present' => arabic
            ? 'معرّف مشروع Firebase غير موجود'
            : 'Firebase project ID is missing',
        'cloudflare_queue_configured' => arabic
            ? 'إعدادات Cloudflare Queue غير مكتملة'
            : 'Cloudflare Queue configuration is incomplete',
        _ => code,
      };

  @override
  Widget build(BuildContext context) {
    final missing = widget.pushReadiness['missing'] is List
        ? (widget.pushReadiness['missing'] as List)
            .map((value) => value.toString())
            .toList()
        : const <String>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'إشعار فوري عبر FCM', 'Live Push notification via FCM'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              adminText(
                context,
                'هذا مسار مستقل عن إعلان صندوق RAVEN23 الداخلي. تُرسل الرسالة إلى اشتراكات FCM النشطة عبر طابور آمن؛ والإدراج في الطابور لا يثبت وصول الإشعار إلى الهاتف.',
                'This is separate from the RAVEN23 in-app inbox. Messages are queued to active FCM subscriptions through the protected outbox; queueing does not prove phone receipt.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 10),
            Text(
              adminText(
                context,
                'اشتراكات FCM المسجلة: ${widget.fcmSubscriptions}',
                'Registered FCM subscriptions: ${widget.fcmSubscriptions}',
              ),
              style: const TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              adminText(
                context,
                'مسار التسليم: ${widget.dispatchDriver}',
                'Delivery route: ${widget.dispatchDriver}',
              ),
              style: const TextStyle(color: _muted, fontWeight: FontWeight.w700),
            ),
            if (!widget.pushReady) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _raised,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      adminText(
                        context,
                        'لم يجهز الخادم إرسال FCM بعد. هذه أسباب التعطيل التي أبلغ بها الباك إند:',
                        'The server has not prepared FCM delivery. Backend readiness checks report:',
                      ),
                      style: const TextStyle(color: _muted, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    if (missing.isEmpty)
                      Text(
                        adminText(
                          context,
                          'لا تتوفر تفاصيل التشخيص بعد. حدّث الباك إند ثم أعد تحميل الصفحة.',
                          'No readiness details are available yet. Update the backend and reload this page.',
                        ),
                        style: const TextStyle(color: _muted),
                      )
                    else
                      for (final code in missing)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.error_outline, size: 17, color: Color(0xFFFF7777)),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  _readinessLabel(code, Localizations.localeOf(context).languageCode == 'ar'),
                                  style: const TextStyle(color: _muted, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _audience,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: adminText(context, 'الجمهور المستهدف', 'Target audience'),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(adminText(context, 'كل الأجهزة المسجلة', 'All registered devices')),
                  ),
                  DropdownMenuItem(
                    value: 'user',
                    child: Text(adminText(context, 'حساب محدد بالبريد', 'One account by email')),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _audience = value ?? 'all'),
              ),
              if (_audience == 'user') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _targetEmail,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: adminText(context, 'بريد حساب RAVEN23 المستهدف', 'Target RAVEN23 account email'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                enabled: !_busy,
                maxLength: 100,
                decoration: InputDecoration(
                  labelText: adminText(context, 'عنوان إشعار Push', 'Push notification title'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: adminText(context, 'نص إشعار Push', 'Push notification message'),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : _send,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(adminText(context, 'إرسال إشعار Push', 'Send Push notification')),
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RuntimeSettingsEditor extends StatefulWidget {
  const _RuntimeSettingsEditor({
    required this.settings,
    required this.controller,
    required this.onSaved,
  });

  final Map<String, dynamic> settings;
  final AdminAppController controller;
  final Future<void> Function() onSaved;

  @override
  State<_RuntimeSettingsEditor> createState() => _RuntimeSettingsEditorState();
}

class _RuntimeSettingsEditorState extends State<_RuntimeSettingsEditor> {
  late bool _maintenanceMode;
  late final TextEditingController _message;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _maintenanceMode = widget.settings['maintenance_mode'] == true;
    _message = TextEditingController(text: widget.settings['maintenance_message']?.toString() ?? '');
  }

  @override
  void didUpdateWidget(covariant _RuntimeSettingsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_saving && oldWidget.settings != widget.settings) {
      _maintenanceMode = widget.settings['maintenance_mode'] == true;
      _message.text = widget.settings['maintenance_message']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final success = adminText(context, 'تم حفظ إعدادات الصيانة وتسجيلها في سجل العمليات.', 'Maintenance settings saved and recorded in the audit log.');
    setState(() => _saving = true);
    try {
      await widget.controller.updateRuntimeSettings(
        maintenanceMode: _maintenanceMode,
        message: _message.text,
      );
      await widget.onSaved();
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } catch (error) {
      if (context.mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.controller.can('config.write');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              adminText(context, 'التحكم الفعلي في النظام', 'Live system controls'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              adminText(context, 'تغيير وضع الصيانة ورسالة الصيانة العامة. لا تُعرض مفاتيح البيئة أو الأسرار هنا.', 'Change maintenance mode and its public message. Environment variables and secrets are never exposed here.'),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _maintenanceMode,
              activeThumbColor: _accent,
              onChanged: !canEdit || _saving ? null : (value) => setState(() => _maintenanceMode = value),
              title: Text(adminText(context, 'وضع الصيانة', 'Maintenance mode')),
              subtitle: Text(_maintenanceMode
                  ? adminText(context, 'مفعّل: ستُرفض عمليات دخول المستخدمين العادية.', 'Enabled: ordinary user sign-in and platform access are blocked.')
                  : adminText(context, 'متوقف: المنظومة تعمل بصورة طبيعية.', 'Disabled: the platform operates normally.')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              enabled: canEdit && !_saving,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: adminText(context, 'رسالة الصيانة', 'Maintenance message')),
            ),
            if (!canEdit)
              Text(
                adminText(context, 'تحتاج إلى صلاحية config.write لتعديل هذه الإعدادات.', 'The config.write permission is required to change these settings.'),
                style: const TextStyle(color: _muted),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: !canEdit || _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_outlined),
              label: Text(adminText(context, 'حفظ إعدادات النظام', 'Save system settings')),
              style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserActionPanel extends StatefulWidget {
  const _UserActionPanel({
    required this.item,
    required this.controller,
    required this.onChanged,
  });

  final Map<dynamic, dynamic> item;
  final AdminAppController controller;
  final Future<void> Function() onChanged;

  @override
  State<_UserActionPanel> createState() => _UserActionPanelState();
}

class _UserActionPanelState extends State<_UserActionPanel> {
  bool _busy = false;

  String get _id => widget.item['id']?.toString() ?? '';
  String get _email => widget.item['email']?.toString() ?? '';
  bool get _isAdmin => widget.item['is_admin'] == true;

  bool get _hasActiveAdFree {
    final values = widget.item['entitlements'];
    if (values is! List) return false;
    return values.any((value) =>
        value is Map && value['code'] == 'ad_free' && value['active'] == true);
  }

  Future<bool> _confirm(String title, String message) async {
    final navigator = Navigator.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تأكيد', 'Confirm')),
          ),
        ],
      ),
    );
    return result == true && navigator.mounted;
  }

  Future<void> _run(
    Future<void> Function() action,
    String success, {
    bool closeSheet = false,
  }) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted || !navigator.mounted || !messenger.mounted) return;
      await widget.onChanged();
      if (!mounted || !navigator.mounted || !messenger.mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(success)));
      if (closeSheet) navigator.pop();
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (context.mounted) setState(() => _busy = false);
    }
  }

  Future<void> _suspend() async {
    final reason = TextEditingController();
    final successMessage = adminText(
      context,
      'تم تعليق الحساب وإلغاء جلساته.',
      'The account was suspended and its sessions revoked.',
    );
    final value = await _showDialogAndWaitForTransition<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'تعليق حساب المستخدم', 'Suspend user account')),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: InputDecoration(labelText: adminText(dialogContext, 'سبب التعليق', 'Reason for suspension')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(reason.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'تعليق الحساب', 'Suspend account')),
          ),
        ],
      ),
    );
    reason.dispose();
    if (value == null || !mounted) return;
    await _run(
      () => widget.controller.suspendUser(_id, reason: value),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _restore() async {
    final title = adminText(context, 'استعادة الحساب', 'Restore account');
    final message = adminText(
      context,
      'سيُعاد السماح للحساب بتسجيل الدخول واستخدام الخدمات.',
      'This account will be allowed to sign in and use the platform again.',
    );
    final successMessage = adminText(
      context,
      'تمت استعادة الحساب.',
      'The account was restored.',
    );
    final ok = await _confirm(title, message);
    if (!ok || !mounted) return;
    await _run(
      () => widget.controller.restoreUser(_id),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _revokeSessions() async {
    final title = adminText(context, 'إلغاء جلسات المستخدم', 'Revoke user sessions');
    final message = adminText(
      context,
      'سيتم إبطال جميع جلسات RAVEN23 النشطة لهذا المستخدم.',
      'All active RAVEN23 user sessions will be invalidated.',
    );
    final successMessage = adminText(
      context,
      'تم إلغاء جلسات المستخدم.',
      'User sessions were revoked.',
    );
    final ok = await _confirm(title, message);
    if (!ok || !mounted) return;
    await _run(
      () => widget.controller.revokeUserSessions(_id),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _warn() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final successMessage = adminText(
      context,
      'تم إرسال التحذير إلى صندوق المستخدم.',
      'The warning was added to the user inbox.',
    );
    final result = await _showDialogAndWaitForTransition<Map<String, String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'إرسال تحذير للمستخدم', 'Send user warning')),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  maxLength: 160,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: adminText(dialogContext, 'عنوان التحذير', 'Warning title')),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: body,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 5000,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: adminText(dialogContext, 'نص التحذير', 'Warning message')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: title.text.trim().length < 2 || body.text.trim().length < 2
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'title': title.text.trim(),
                        'body': body.text.trim(),
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'إرسال التحذير', 'Send warning')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
    if (result == null || !mounted) return;
    await _run(
      () => widget.controller.warnUser(_id, title: result['title']!, body: result['body']!),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _manageEntitlement() async {
    if (_hasActiveAdFree) {
      final title = adminText(
        context,
        'إلغاء ميزة إزالة الإعلانات',
        'Revoke ad-free entitlement',
      );
      final message = adminText(
        context,
        'سيتم تسجيل حدث إلغاء في سجل الاشتراكات وإيقاف الاستحقاق.',
        'A revocation event will be recorded in the subscription ledger and the entitlement will be stopped.',
      );
      final successMessage = adminText(
        context,
        'تم إلغاء الاستحقاق.',
        'The entitlement was revoked.',
      );
      final ok = await _confirm(title, message);
      if (!ok || !mounted) return;
      await _run(
        () => widget.controller.updateUserEntitlement(_id, action: 'revoke'),
        successMessage,
        closeSheet: true,
      );
      return;
    }

    final successMessage = adminText(
      context,
      'تم منح إزالة الإعلانات وتسجيل الحدث.',
      'Ad-free access was granted and recorded.',
    );
    final daysController = TextEditingController(text: '30');
    final raw = await _showDialogAndWaitForTransition<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'منح إزالة الإعلانات', 'Grant ad-free access')),
        content: TextField(
          controller: daysController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: adminText(dialogContext, 'المدة بالأيام (1–3650)', 'Duration in days (1–3650)')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(daysController.text.trim()),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'منح الاستحقاق', 'Grant access')),
          ),
        ],
      ),
    );
    daysController.dispose();
    final days = int.tryParse(raw ?? '');
    if (days == null || days < 1 || days > 3650 || !mounted) return;
    await _run(
      () => widget.controller.updateUserEntitlement(_id, action: 'grant', days: days),
      successMessage,
      closeSheet: true,
    );
  }

  Future<void> _delete() async {
    final emailController = TextEditingController();
    final successMessage = adminText(
      context,
      'تم حذف حساب المستخدم.',
      'The user account was deleted.',
    );
    final wallet = widget.item['wallet'];
    final balance = wallet is Map
        ? int.tryParse(wallet['balance_cents']?.toString() ?? '0') ?? 0
        : 0;
    final currency = wallet is Map
        ? wallet['currency']?.toString() ?? 'USD'
        : 'USD';
    bool acknowledge = false;
    final result = await _showDialogAndWaitForTransition<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(adminText(dialogContext, 'حذف حساب المستخدم نهائيًا', 'Permanently delete user account')),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(adminText(dialogContext, 'هذا الإجراء غير قابل للتراجع. اكتب البريد الإلكتروني الكامل لتأكيد الهوية.', 'This action cannot be undone. Type the exact account email to confirm the identity.')),
                const SizedBox(height: 16),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(labelText: _email),
                ),
                if (balance > 0) ...[
                  const SizedBox(height: 16),
                  Text(
                    adminText(
                      dialogContext,
                      'تنبيه: رصيد المحفظة الحالي ${(balance / 100).toStringAsFixed(2)} $currency وسيُفقد مع حذف الحساب.',
                      'Warning: the current wallet balance is ${(balance / 100).toStringAsFixed(2)} $currency and will be lost when the account is deleted.',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: acknowledge,
                    onChanged: (value) => setDialogState(() => acknowledge = value ?? false),
                    title: Text(adminText(dialogContext, 'أقرّ بفقدان رصيد المحفظة', 'I acknowledge the wallet credit loss')),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(adminText(dialogContext, 'إلغاء', 'Cancel'))),
            FilledButton(
              onPressed: emailController.text.trim().toLowerCase() != _email.toLowerCase() || (balance > 0 && !acknowledge)
                  ? null
                  : () => Navigator.of(dialogContext).pop({
                        'email': emailController.text.trim(),
                        'acknowledge': acknowledge,
                      }),
              style: FilledButton.styleFrom(backgroundColor: _accent),
              child: Text(adminText(dialogContext, 'حذف نهائي', 'Delete permanently')),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    if (result == null || !mounted) return;
    await _run(
      () => widget.controller.deleteUser(
        _id,
        email: result['email'].toString(),
        acknowledgeWalletCredit: result['acknowledge'] == true,
      ),
      successMessage,
      closeSheet: true,
    );
  }

  Widget _actionButton(String title, IconData icon, VoidCallback action) =>
      OutlinedButton.icon(
        onPressed: _busy ? null : action,
        icon: Icon(icon, size: 18),
        label: Text(title),
      );

  Widget _spacedActionButton(
    String title,
    IconData icon,
    VoidCallback action,
  ) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _actionButton(title, icon, action),
      );

  @override
  Widget build(BuildContext context) {
    final permissions = widget.controller;
    if (_isAdmin) {
      return const _Notice(
        text: 'Administrator and owner accounts are protected from user lifecycle actions. Manage their access in the Administrators section.',
      );
    }
    final suspended = widget.item['account_status']?.toString() == 'suspended';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Text(
          adminText(context, 'إجراءات إدارة الحساب', 'Account management actions'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        if (permissions.can('users.suspend') && !suspended)
          _spacedActionButton(adminText(context, 'تعليق الحساب', 'Suspend account'), Icons.pause_circle_outline, _suspend),
        if (permissions.can('users.restore') && suspended)
          _spacedActionButton(adminText(context, 'استعادة الحساب', 'Restore account'), Icons.play_circle_outline, _restore),
        if (permissions.can('users.sessions.revoke'))
          _spacedActionButton(adminText(context, 'إلغاء الجلسات', 'Revoke sessions'), Icons.phonelink_erase, _revokeSessions),
        if (permissions.can('users.subscription.manage'))
          _spacedActionButton(
            _hasActiveAdFree
                ? adminText(context, 'إلغاء إزالة الإعلانات', 'Revoke ad-free')
                : adminText(context, 'منح إزالة الإعلانات', 'Grant ad-free'),
            Icons.card_membership_outlined,
            _manageEntitlement,
          ),
        if (permissions.can('users.warn'))
          _spacedActionButton(adminText(context, 'إرسال تحذير', 'Send warning'), Icons.warning_amber_outlined, _warn),
        if (permissions.can('users.delete'))
          _spacedActionButton(adminText(context, 'حذف الحساب', 'Delete account'), Icons.delete_forever_outlined, _delete),
        if (_busy) const LinearProgressIndicator(color: _accent),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(icon, size: 36, color: _muted),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, height: 1.5),
              ),
            ],
          ),
        ),
      );
}


class _AppConfigEditor extends StatefulWidget {
  const _AppConfigEditor({
    required this.data,
    required this.controller,
    required this.onSaved,
  });

  final Map<String, dynamic> data;
  final AdminAppController controller;
  final Future<void> Function() onSaved;

  @override
  State<_AppConfigEditor> createState() => _AppConfigEditorState();
}

class _AppConfigEditorState extends State<_AppConfigEditor> {
  late final TextEditingController _json;
  int? _draftId;
  bool _dirty = false;
  bool _busy = false;
  bool _syncOnNextData = false;

  bool get _canPublish => widget.controller.can('config.publish');

  Map<String, dynamic> _defaults() => {
        'features': {
          'enable_stream': true,
          'enable_download': true,
          'enable_live_tv': true,
          'enable_ott': true,
        },
        'branding': {
          'app_logo_url': '',
          'cinemax_logo': 'default',
        },
        'network': {
          'flixquest_api_instances': <String>[],
          'flixquest_api_url_v2': '',
          'tmdb_proxy': '',
        },
        'ads': {
          'banner_ad_network': 'adsterra',
          'hosted_banner_mode': 'stack',
          'unity_game_id_android': '5445375',
          'unity_banner_placement_id': 'Banner_Android',
          'unity_test_mode': false,
        },
        'banners': <dynamic>[],
        'occasional_theme': {
          'schema_version': 2,
          'enabled': false,
          'allow_user_selection': false,
          'effects_enabled': true,
          'allow_user_effects_toggle': false,
          'default_theme_id': '',
          'active_theme_id': '',
          'themes': <dynamic>[],
        },
      };

  @override
  void initState() {
    super.initState();
    final initial = _initialDraftOrActive();
    _draftId = initial.$1;
    _json = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(initial.$2));
  }

  (int?, Map<String, dynamic>) _initialDraftOrActive() {
    final drafts = widget.data['drafts'];
    if (_canPublish && drafts is List && drafts.isNotEmpty && drafts.first is Map) {
      final draft = Map<String, dynamic>.from(drafts.first as Map);
      final payload = draft['payload'];
      if (payload is Map) {
        return (
          int.tryParse(draft['id']?.toString() ?? ''),
          Map<String, dynamic>.from(payload),
        );
      }
    }
    final active = widget.data['active'];
    if (active is Map && active['payload'] is Map) {
      final item = Map<String, dynamic>.from(active);
      return (
        null,
        Map<String, dynamic>.from(item['payload'] as Map),
      );
    }
    return (null, _defaults());
  }

  @override
  void didUpdateWidget(covariant _AppConfigEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (((!_dirty && !_busy) || _syncOnNextData) && oldWidget.data != widget.data) {
      final initial = _initialDraftOrActive();
      _draftId = initial.$1;
      _json.text = const JsonEncoder.withIndent('  ').convert(initial.$2);
      _dirty = false;
      _syncOnNextData = false;
    }
  }

  @override
  void dispose() {
    _json.dispose();
    super.dispose();
  }

  Map<String, dynamic> _parsePayload() {
    final decoded = jsonDecode(_json.text);
    if (decoded is! Map) {
      throw const FormatException('The root JSON value must be an object.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _saveDraft() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final payload = _parsePayload();
      final revision = _draftId == null
          ? await widget.controller.createAppConfigDraft(payload)
          : await widget.controller.updateAppConfigDraft(
              revisionId: _draftId!,
              payload: payload,
            );
      _draftId = int.tryParse(revision['id']?.toString() ?? '') ?? _draftId;
      _dirty = false;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(adminText(
            context,
            'تم حفظ مسودة إعدادات التطبيق.',
            'App configuration draft saved.',
          )),
        ),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishDraft() async {
    final id = _draftId;
    if (id == null || !_canPublish) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'نشر إعدادات التطبيق؟', 'Publish app configuration?')),
        content: Text(adminText(
          dialogContext,
          'سيتم تفعيل هذه النسخة فورًا على العملاء الذين يجلبون إعدادات Laravel. ستبقى النسخ السابقة محفوظة للاسترجاع.',
          'This revision becomes active for clients fetching Laravel configuration. Previous published revisions remain available for restore.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'نشر', 'Publish')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.controller.publishAppConfigDraft(id);
      _dirty = false;
      _draftId = null;
      _syncOnNextData = true;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم نشر إعدادات التطبيق.', 'App configuration published.'))),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreRevision(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(adminText(dialogContext, 'استرجاع نسخة منشورة؟', 'Restore published revision?')),
        content: Text(adminText(
          dialogContext,
          'سيتم إنشاء نسخة منشورة جديدة من محتوى النسخة المحددة. لن يتم حذف أي سجل تاريخي.',
          'A new published revision will be created from this snapshot. No historical revision will be deleted.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(adminText(dialogContext, 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _accent),
            child: Text(adminText(dialogContext, 'استرجاع', 'Restore')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.controller.restoreAppConfigRevision(id);
      _dirty = false;
      _draftId = null;
      _syncOnNextData = true;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'تم إنشاء نسخة استرجاع ونشرها.', 'A new restore revision was published.'))),
      );
      await widget.onSaved();
    } catch (error) {
      if (mounted && messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _loadDraft(Map<dynamic, dynamic> item) {
    final payload = item['payload'];
    if (payload is! Map) return;
    setState(() {
      _draftId = int.tryParse(item['id']?.toString() ?? '');
      _json.text = const JsonEncoder.withIndent('  ').convert(payload);
      _dirty = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.data['active'];
    final drafts = widget.data['drafts'] is List
        ? (widget.data['drafts'] as List).whereType<Map>().toList()
        : <Map>[];
    final history = widget.data['history'] is List
        ? (widget.data['history'] as List).whereType<Map>().toList()
        : <Map>[];
    final activeId = active is Map ? active['id']?.toString() : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  adminText(context, 'إعدادات التطبيق المنشورة', 'Published app configuration'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  activeId == null
                      ? adminText(context, 'لا توجد نسخة منشورة بعد؛ سيستخدم التطبيق القيم الافتراضية الآمنة.', 'No revision is published yet; clients use safe defaults.')
                      : adminText(context, 'النسخة النشطة رقم $activeId', 'Active revision #$activeId'),
                  style: const TextStyle(color: _muted),
                ),
                const SizedBox(height: 8),
                Text(
                  adminText(
                    context,
                    'يُسمح فقط بالحقول العامة المحددة. لا تضع مفاتيح API أو أسرارًا أو عنوان الخادم هنا؛ سيرفض الخادم الحقول غير المعتمدة.',
                    'Only allowlisted public fields are accepted. Do not enter API keys, secrets or the backend URL; the server rejects unsupported fields.',
                  ),
                  style: const TextStyle(color: _muted, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _draftId == null
                      ? adminText(context, 'إنشاء مسودة إعدادات', 'Create configuration draft')
                      : adminText(context, 'تعديل المسودة رقم $_draftId', 'Edit draft #$_draftId'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _json,
                  readOnly: !_canPublish || _busy,
                  minLines: 14,
                  maxLines: 28,
                  maxLength: 30000,
                  keyboardType: TextInputType.multiline,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: InputDecoration(
                    hintText: '{\n  "features": { ... }\n}',
                    helperText: adminText(context, 'JSON منظم — تُراجع صحة كل قسم عند الحفظ.', 'Structured JSON — each section is validated when saved.'),
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() => _dirty = true),
                ),
                if (!_canPublish)
                  Text(
                    adminText(context, 'تحتاج إلى صلاحية config.publish لإنشاء المسودات أو نشرها.', 'The config.publish permission is required to create or publish drafts.'),
                    style: const TextStyle(color: _muted),
                  ),
                const SizedBox(height: 12),
                if (_canPublish)
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _saveDraft,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(adminText(context, 'حفظ المسودة', 'Save draft')),
                      ),
                      FilledButton.icon(
                        onPressed: _busy || _draftId == null || _dirty ? null : _publishDraft,
                        icon: _busy
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.publish_outlined),
                        label: Text(adminText(context, 'نشر النسخة', 'Publish revision')),
                        style: FilledButton.styleFrom(backgroundColor: _accent),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (_canPublish && drafts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(adminText(context, 'المسودات المحفوظة', 'Saved drafts'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  for (final item in drafts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(adminText(context, 'مسودة رقم ${item['id']}', 'Draft #${item['id']}')),
                      subtitle: Text(item['created_at']?.toString() ?? ''),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _loadDraft(item),
                        child: Text(adminText(context, 'تحميل', 'Load')),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (history.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(adminText(context, 'سجل النسخ المنشورة', 'Published revision history'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  for (final item in history)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history, color: _muted),
                      title: Text(adminText(context, 'نسخة رقم ${item['id']}', 'Revision #${item['id']}')),
                      subtitle: Text(item['published_at']?.toString() ?? ''),
                      trailing: _canPublish
                          ? TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => _restoreRevision(
                                        int.tryParse(item['id']?.toString() ?? '') ?? 0,
                                      ),
                              child: Text(adminText(context, 'استرجاع', 'Restore')),
                            )
                          : null,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
