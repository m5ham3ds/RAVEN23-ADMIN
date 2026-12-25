import 'dart:async';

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

  Future<dynamic> deleteAdmin(String path) => _request('DELETE', path);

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
  }) {
    unawaited(restoreSession());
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

  Future<void> createRelease({
    required String version,
    required int buildNumber,
    required String downloadUrl,
    required String releaseNotes,
    required bool forceUpdate,
  }) async {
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
        'platform': 'android',
        'channel': 'stable',
        'version': version.trim(),
        'build_number': buildNumber,
        'download_url': downloadUrl.trim(),
        'release_notes': releaseNotes.trim(),
        'force_update': forceUpdate,
      },
    );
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
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AdminAppController>.value(
      value: _controller,
      child: Consumer<AdminAppController>(
        builder: (context, state, child) => MaterialApp(
          title: 'RAVEN23 ADMIN',
          debugShowCheckedModeBanner: false,
          theme: _adminTheme(),
          locale: state.locale,
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: state.isRestoring
              ? const _RestorePage()
              : state.session == null
                  ? const _AdminSignInPage()
                  : const _AdminShell(),
        ),
      ),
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
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: _outline),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _surface,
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
                  const SizedBox(height: 8),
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
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 14),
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
                    const SizedBox(height: 8),
                    Text(
                      adminText(
                        context,
                        'أضف مفتاح الإعداد التالي إلى تطبيق Authenticator لديك، ثم أدخل الرمز المكوّن من 6 أرقام. احتفظ بالمفتاح سرًا.',
                        'Add the setup key below to your authenticator app, then enter its six-digit code. Keep this key private.',
                      ),
                      style: const TextStyle(color: _muted, height: 1.5),
                    ),
                    if (state.mfaSetupSecret != null) ...[
                      const SizedBox(height: 12),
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
                      const SizedBox(height: 8),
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
                    const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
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
          const SizedBox(height: 14),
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
  ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AdminAppController>();
    final visible = _destinations
        .where((item) => state.can(item.permission))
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

    return Scaffold(
      appBar: AppBar(
        leading: wide
            ? null
            : Builder(
                builder: (context) => IconButton(
                  tooltip: adminText(context, 'القائمة', 'Menu'),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu),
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
            const Text(
              'RAVEN23 ADMIN',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: adminText(context, 'تغيير اللغة', 'Change language'),
            onPressed: state.toggleLocale,
            icon: const Icon(Icons.language),
          ),
          IconButton(
            tooltip: adminText(context, 'تسجيل الخروج', 'Sign out'),
            onPressed: state.isBusy ? null : () => state.logout(),
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 6),
        ],
      ),
      drawer: wide
          ? null
          : Drawer(
              backgroundColor: _page,
              child: SafeArea(
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'ADMINISTRATION',
                          style: TextStyle(
                            color: _accent,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.8,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (var i = 0; i < visible.length; i++)
                            ListTile(
                              selected: i == index,
                              leading: Icon(visible[i].icon),
                              title: Text(_label(context, visible[i])),
                              onTap: () {
                                setState(() => _selectedIndex = i);
                                Navigator.of(context).pop();
                              },
                            ),
                        ],
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.verified_user_outlined),
                      title: Text(state.session?.displayName ?? 'Admin'),
                      subtitle: Text(state.session?.email ?? ''),
                    ),
                  ],
                ),
              ),
            ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: (value) =>
                  setState(() => _selectedIndex = value),
              labelType: NavigationRailLabelType.all,
              backgroundColor: _surface,
              destinations: [
                for (final item in visible)
                  NavigationRailDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.icon, color: _accent),
                    label: Text(_label(context, item)),
                  ),
              ],
            ),
          Expanded(
            child: _AdminResourcePage(
              key: ValueKey(selected.endpoint),
              title: _label(context, selected),
              endpoint: selected.endpoint,
              permission: selected.permission,
              isOverview: selected.endpoint == 'admin/overview',
            ),
          ),
        ],
      ),
    );
  }

  String _label(BuildContext context, _AdminDestination item) =>
      adminText(context, item.titleAr, item.titleEn);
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
  final TextEditingController _releaseUrl = TextEditingController();
  final TextEditingController _releaseNotes = TextEditingController();
  final Set<String> _administratorPermissions = {'dashboard.read'};
  String _searchQuery = '';
  bool _grantingAdministrator = false;
  bool _creatingRelease = false;
  bool _forceUpdate = false;

  static const _grantablePermissions = <String>[
    'dashboard.read',
    'users.read',
    'users.suspend',
    'users.restore',
    'users.sessions.revoke',
    'notifications.read',
    'notifications.publish',
    'releases.read',
    'releases.publish',
    'releases.block',
    'releases.restore',
    'config.read',
    'config.write',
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
      _future = _load();
    });
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    try {
      await _future;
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
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(margin, 22, margin, 36),
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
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
        padding: const EdgeInsets.all(12),
        child: Row(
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
              adminText(context, 'إضافة إصدار Android', 'Add Android release'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              adminText(
                context,
                'يُحفظ الإصدار كمسودة أولًا. النشر والحظر والاستعادة إجراءات منفصلة ومدققة.',
                'A release is saved as a draft first. Publish, block and restore are separate audited actions.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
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
            const SizedBox(height: 8),
            TextField(
              controller: _releaseBuild,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: adminText(context, 'رقم البناء', 'Build number'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _releaseUrl,
              enabled: !_creatingRelease,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: adminText(context, 'رابط APK آمن HTTPS', 'HTTPS APK download URL'),
              ),
            ),
            const SizedBox(height: 8),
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
    if (_releaseVersion.text.trim().isEmpty ||
        buildNumber == null ||
        buildNumber < 1 ||
        _releaseUrl.text.trim().isEmpty) {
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

    setState(() => _creatingRelease = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await state.createRelease(
        version: _releaseVersion.text,
        buildNumber: buildNumber,
        downloadUrl: _releaseUrl.text,
        releaseNotes: _releaseNotes.text,
        forceUpdate: _forceUpdate,
      );
      _releaseVersion.clear();
      _releaseBuild.clear();
      _releaseUrl.clear();
      _releaseNotes.clear();
      _forceUpdate = false;
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminText(context, 'حُفظ الإصدار كمسودة.', 'Release saved as a draft.'))),
      );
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
    if (widget.endpoint == 'admin/administrators' &&
        controller.can('admins.revoke') &&
        item['role']?.toString() != 'owner') {
      trailing = IconButton(
        tooltip: adminText(context, 'إلغاء الصلاحية', 'Revoke access'),
        onPressed: () => _confirmRevokeAdministrator(context, item),
        icon: const Icon(Icons.person_remove_alt_1_outlined),
      );
    } else if (widget.endpoint == 'admin/releases') {
      trailing = _releaseActionButton(context, item, controller);
    }

    final title = widget.endpoint == 'admin/users'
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
    final subtitle = widget.endpoint == 'admin/users'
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

    return Card(
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: _raised,
          child: Icon(Icons.circle, size: 10, color: _accent),
        ),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
        trailing: trailing,
      ),
    );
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

  Future<void> _runReleaseAction(
    BuildContext context,
    AdminAppController controller,
    String id,
    String action,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.updateReleaseStatus(id, action);
      if (!mounted) return;
      await _refresh();
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              switch (action) {
                'publish' => adminText(context, 'تم نشر الإصدار.', 'Release published.'),
                'block' => adminText(context, 'تم حظر الإصدار.', 'Release blocked.'),
                _ => adminText(context, 'تمت استعادة الإصدار.', 'Release restored.'),
              },
            ),
          ),
        );
      }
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
            const SizedBox(height: 6),
            Text(
              adminText(
                context,
                'أدخل البريد الذي سجّل به المستخدم في RAVEN23. لن يتم إنشاء حساب أو كلمة مرور جديدة.',
                'Enter the email the user already uses in RAVEN23. No new account or password is created.',
              ),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            const SizedBox(height: 14),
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
            const SizedBox(height: 8),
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
                    spacing: 8,
                    runSpacing: 4,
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
            const SizedBox(height: 8),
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
      if (!mounted) return;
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

    final metrics = data is Map
        ? (data['metrics'] is Map
            ? data['metrics'] as Map
            : data['summary'] is Map
                ? data['summary'] as Map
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
                    width: 210,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _metricLabel(entry.key.toString()),
                              style: const TextStyle(color: _muted),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              entry.value.toString(),
                              style: const TextStyle(
                                fontSize: 28,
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

    if (data is List && metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...metricCards,
          const SizedBox(height: 14),
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
        ],
      );
    }

    if (metricCards.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: metricCards,
      );
    }

    if (data is List && data.isEmpty) {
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
      if (data.isEmpty) {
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
      return Column(
        children: [
          for (final item in data.take(100))
            if (item is Map) _recordCard(context, item),
        ],
      );
    }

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

  Future<void> _confirmRevokeAdministrator(
    BuildContext context,
    Map<dynamic, dynamic> item,
  ) async {
    final membershipId = item['id']?.toString() ?? '';
    if (membershipId.isEmpty || item['role']?.toString() == 'owner') return;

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
    if (confirmed != true || !context.mounted) return;

    final controller = context.read<AdminAppController>();
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = adminText(
      context,
      'تم إلغاء صلاحية المشرف.',
      'Administrator access was revoked.',
    );

    try {
      await controller.revokeAdministrator(membershipId);
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(successMessage)));
      }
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
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 8),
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
