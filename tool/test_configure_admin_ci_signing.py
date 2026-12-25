from pathlib import Path
import tempfile
import unittest

from configure_admin_ci_signing import configure


KOTLIN_TEMPLATE = '''plugins {
    id("com.android.application")
}

android {
    namespace = "com.m5ham3ds.raven23admin"
    defaultConfig {
        applicationId = "com.m5ham3ds.raven23admin"
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
'''

GROOVY_TEMPLATE = '''plugins {
    id 'com.android.application'
}

android {
    namespace 'com.m5ham3ds.raven23admin'
    defaultConfig {
        applicationId 'com.m5ham3ds.raven23admin'
    }
    buildTypes {
        release {
            signingConfig signingConfigs.debug
        }
    }
}
'''


class ConfigureAdminCiSigningTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.app = self.root / "android" / "app"
        self.app.mkdir(parents=True)

    def tearDown(self):
        self.temp.cleanup()

    def write_gradle(self, name, content):
        path = self.app / name
        path.write_text(content, encoding="utf-8")
        return path

    def test_kotlin_release_uses_cached_keystore_and_has_local_fallback(self):
        path = self.write_gradle("build.gradle.kts", KOTLIN_TEMPLATE)
        self.assertEqual(configure(self.root), 0)
        updated = path.read_text(encoding="utf-8")
        self.assertIn('create("ciDevelopment")', updated)
        self.assertIn("storeFile = ciDevelopmentKeystore", updated)
        self.assertIn(
            'signingConfig = if (ciDevelopmentKeystore.isFile) signingConfigs.getByName("ciDevelopment") else signingConfigs.getByName("debug")',
            updated,
        )
        self.assertEqual(configure(self.root, verify_only=True), 0)

    def test_groovy_release_uses_cached_keystore_and_has_local_fallback(self):
        path = self.write_gradle("build.gradle", GROOVY_TEMPLATE)
        self.assertEqual(configure(self.root), 0)
        updated = path.read_text(encoding="utf-8")
        self.assertIn("ciDevelopment {", updated)
        self.assertIn("storeFile ciDevelopmentKeystore", updated)
        self.assertIn(
            "signingConfig = ciDevelopmentKeystore.isFile() ? signingConfigs.ciDevelopment : signingConfigs.debug",
            updated,
        )
        self.assertEqual(configure(self.root, verify_only=True), 0)

    def test_configuration_is_idempotent(self):
        path = self.write_gradle("build.gradle.kts", KOTLIN_TEMPLATE)
        self.assertEqual(configure(self.root), 0)
        first = path.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root), 0)
        self.assertEqual(path.read_text(encoding="utf-8"), first)


if __name__ == "__main__":
    unittest.main()
