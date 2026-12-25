from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


class AdminBuildConfigurationTests(unittest.TestCase):
    def test_android_ci_build_uses_live_backend_api_root(self):
        workflow = (ROOT / ".github/workflows/android-ci.yml").read_text(encoding="utf-8")
        self.assertIn(
            "--dart-define=RAVEN23_ADMIN_API_URL=https://raven23-backend.onrender.com/api/v1",
            workflow,
        )
        self.assertNotIn("admin-api-not-configured.invalid", workflow)

    def test_android_ci_build_uses_the_existing_raven23_web_oauth_client(self):
        workflow = (ROOT / ".github/workflows/android-ci.yml").read_text(encoding="utf-8")
        source = (ROOT / "lib/admin_google_sign_in.dart").read_text(encoding="utf-8")
        client_id = "1021333219041-pvcdfbbia4qm8auut13usj6sf329ebb3.apps.googleusercontent.com"
        self.assertIn(f"--dart-define=RAVEN23_GOOGLE_SERVER_CLIENT_ID={client_id}", workflow)
        self.assertIn(client_id, source)

    def test_release_signing_is_bound_to_cached_ci_keystore(self):
        workflow = (ROOT / ".github/workflows/android-ci.yml").read_text(encoding="utf-8")
        script = ROOT / "tool/configure_admin_ci_signing.py"
        self.assertTrue(script.is_file())
        self.assertIn(
            "Configure release APK signing to use the persistent ADMIN CI keystore",
            workflow,
        )

    def test_ci_persists_and_verifies_one_android_signing_certificate(self):
        workflow = (ROOT / ".github/workflows/android-ci.yml").read_text(encoding="utf-8")
        self.assertIn("raven23-admin-debug-signing-v1-${{ github.repository }}", workflow)
        self.assertIn("Verify APK signer matches the persistent ADMIN CI keystore", workflow)
        self.assertIn("tolower($0) ~ /certificate sha-1 digest:/", workflow)


if __name__ == "__main__":
    unittest.main()
