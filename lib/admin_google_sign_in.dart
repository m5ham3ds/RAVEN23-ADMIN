import 'package:google_sign_in/google_sign_in.dart';

/// Google ID-token client for ADMIN. The Web client ID is the audience Laravel
/// verifies; Android OAuth still requires this app's package + signing SHA-1.
class AdminGoogleIdentityClient {
  static const String _serverClientId = String.fromEnvironment(
    'RAVEN23_GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '1021333219041-pvcdfbbia4qm8auut13usj6sf329ebb3.apps.googleusercontent.com',
  );

  static final GoogleSignIn _google = GoogleSignIn.instance;
  static Future<void>? _initialization;

  static Future<void> _ensureInitialized() async {
    if (_initialization != null) {
      await _initialization;
      return;
    }

    try {
      _initialization = _google.initialize(serverClientId: _serverClientId);
      await _initialization;
    } catch (_) {
      _initialization = null;
      rethrow;
    }
  }

  Future<String> authenticate() async {
    await _ensureInitialized();

    if (!_google.supportsAuthenticate()) {
      throw UnsupportedError(
        'Google authentication is not supported on this platform.',
      );
    }

    // Clear any stale Google Credential Manager relationship left behind by
    // an earlier app version before starting a fresh authentication attempt.
    // This does not remove the Android account or revoke OAuth consent.
    await _google.signOut();

    final account = await _google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.trim().isEmpty) {
      throw const FormatException(
        'Google did not return the ID token required by the administrator API. '
        'Check the ADMIN Android package, signing SHA-1 and Web client ID.',
      );
    }

    return idToken;
  }

  Future<void> signOut() async {
    await _ensureInitialized();
    await _google.signOut();
  }
}
