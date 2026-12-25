"""Tests for selected Android ABI Gradle configuration."""

from pathlib import Path
import tempfile
import unittest

from configure_android_abi import SUPPORTED_ABIS, configure


class ConfigureAndroidAbiTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.app_dir = self.root / "android" / "app"
        self.app_dir.mkdir(parents=True)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_gradle(self, suffix: str, content: str) -> Path:
        path = self.app_dir / f"build.gradle{suffix}"
        path.write_text(content, encoding="utf-8")
        return path

    def test_kotlin_template_defaults_to_arm64(self) -> None:
        gradle = self.write_gradle(
            ".kts",
            'android {\n    defaultConfig {\n        applicationId = "com.example.app"\n    }\n}\n',
        )
        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn('abiFilters.addAll(listOf("arm64-v8a"))', updated)
        self.assertIn("abiFilters.clear()", updated)

    def test_every_supported_abi_can_be_selected_in_kotlin(self) -> None:
        gradle = self.write_gradle(
            ".kts",
            'android {\n    defaultConfig {\n        applicationId = "com.example.app"\n    }\n}\n',
        )
        for abi in SUPPORTED_ABIS:
            with self.subTest(abi=abi):
                self.assertEqual(configure(self.root, abi), 0)
                updated = gradle.read_text(encoding="utf-8")
                self.assertIn(f'abiFilters.addAll(listOf("{abi}"))', updated)
                for other_abi in SUPPORTED_ABIS:
                    if other_abis != abi:
                        self.assertNotIn(
                            f'abiFilters.addAll(listOf("{other_abi}"))',
                           updated,
                        )

    def test_groovy_template_accepts_selected_abi(self) -> None:
        gradle = self.write_gradle(
            "",
            'android {\n    defaultConfig {\n        applicationId "com.example.app"\n    }\n}\n',
        )
        self.assertEqual(configure(self.root, "x86_64"), 0)
        self.assertIn("abiFilters.addAll(['x86_64'])", gradle.read_text(encoding="utf-8"))

    def test_is_idempotent(self) -> None:
        gradle = self.write_gradle(
            ".kts",
            'android {\n    defaultConfig {\n        ndk {\n            abiFilters.clear()\n            abiFilters.addAll(listOf("arm64-v8a"))\n        }\n    }\n}\n',
        )
        original = gradle.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root), 0)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_switches_between_generated_abi_choices(self) -> None:
        gradle = self.write_gradle(
            ".kts",
            'android {\n    defaultConfig {\n        ndk {\n            abiFilters.clear()\n            abiFilters.addAll(listOf("arm64-v8a"))\n        }\n    }\n}\n',
        )
        self.assertEqual(configure(self.root, "armeabi-v7a"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn('abiFilters.addAll(listOf("armeabi-v7a"))', updated)
        self.assertNotIn('abiFilters.addAll(listOf("arm64-v8a"))', updated)

    def test_upgrades_legacy_arm64_filter(self) -> None:
        gradle = self.write_gradle(
            ".kts",
            'android {\n    defaultConfig {\n        ndk {\n            abiFilters += listOf("arm64-v8a")\n        }\n    }\n}\n',
        )
        self.assertEqual(configure(self.root, "x86_64"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertNotIn("abiFilters +=", updated)
        self.assertIn('abiFilters.addAll(listOf("x86_64"))', updated)

    def test_refuses_unknown_custom_filter(self) -> None:
        original = 'android {\n    defaultConfig {\n        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }\n    }\n}\n'
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "x86_64"), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_rejects_unsupported_abi(self) -> None:
        gradle = self.write_gradle(".kts", 'android {\n    defaultConfig {\n    }\n}\n')
        original = gradle.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root, "x86"), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_rejects_unrecognized_gradle_layout(self) -> None:
        original = 'android {\n    defaultConfig()\n}\n'
        gradle = self.write_gradle(".ks", original)
        self.assertEqual(configure(self.root), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_requires_exactly_one_app_gradle_file(self) -> None:
        self.write_gradle(".kts", 'android {\n    defaultConfig {\n    }\n}\n')
        self.write_gradle("", 'android {\n    defaultConfig {\n    }\n}\n')
        self.assertEqual(configure(self.root), 1)


if __name__ == "__main__":
    unittest.main()
