"""Unit tests for the generated Android ABI Gradle patcher."""

from pathlib import Path
import tempfile
import unittest

from configure_android_arm64 import configure


class ConfigureAndroidArm64Tests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.app_dir = self.root / "android" / "app"
        self.app_dir.mkdir(parents=True)

    def tearDown(self) -> None:
        self.temp.cleanup()

    def test_patches_flutter_kotlin_dsl_template(self) -> None:
        gradle = self.app_dir / "build.gradle.kts"
        gradle.write_text(
            'android {\n'
            '    defaultConfig {\n'
            '        applicationId = "com.example.app"\n'
            '    }\n'
            '}\n',
            encoding="utf-8",
        )

        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn(
            '        ndk {\n'
            '            abiFilters.clear()\n'
            '            abiFilters.addAll(listOf("arm64-v8a"))\n'
            '        }\n',
            updated,
        )

    def test_patches_groovy_template(self) -> None:
        gradle = self.app_dir / "build.gradle"
        gradle.write_text(
            'android {\n'
            '    defaultConfig {\n'
            '        applicationId "com.example.app"\n'
            '    }\n'
            '}\n',
            encoding="utf-8",
        )

        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn(
            '        ndk {\n'
            '            abiFilters.clear()\n'
            "            abiFilters.addAll(['arm64-v8a'])\n"
            '        }\n',
            updated,
        )

    def test_is_idempotent(self) -> None:
        gradle = self.app_dir / "build.gradle.kts"
        original = (
            'android {\n'
            '    defaultConfig {\n'
            '        ndk {\n'
            '            abiFilters.clear()\n'
            '            abiFilters.addAll(listOf("arm64-v8a"))\n'
            '        }\n'
            '    }\n'
            '}\n'
        )
        gradle.write_text(original, encoding="utf-8")

        self.assertEqual(configure(self.root), 0)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_upgrades_legacy_kotlin_filter(self) -> None:
        gradle = self.app_dir / "build.gradle.kts"
        gradle.write_text(
            'android {\n'
            '    defaultConfig {\n'
            '        ndk {\n'
            '            abiFilters += listOf("arm64-v8a")\n'
            '        }\n'
            '    }\n'
            '}\n',
            encoding="utf-8",
        )

        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertNotIn("abiFilters +=", updated)
        self.assertIn("abiFilters.clear()", updated)
        self.assertIn('abiFilters.addAll(listOf("arm64-v8a"))', updated)

    def test_upgrades_legacy_groovy_filter(self) -> None:
        gradle = self.app_dir / "build.gradle"
        gradle.write_text(
            'android {\n'
            '    defaultConfig {\n'
            '        ndk {\n'
            "            abiFilters 'arm64-v8a'\n"
            '        }\n'
            '    }\n'
            '}\n',
            encoding="utf-8",
        )

        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertNotIn("abiFilters 'arm64-v8a'", updated)
        self.assertIn("abiFilters.addAll(['arm64-v8a'])", updated)

    def test_refuses_to_merge_an_unexpected_existing_filter(self) -> None:
        gradle = self.app_dir / "build.gradle.kts"
        original = (
            'android {\n'
            '    defaultConfig {\n'
            '        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }\n'
            '    }\n'
            '}\n'
        )
        gradle.write_text(original, encoding="utf-8")

        self.assertEqual(configure(self.root), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_rejects_unrecognized_gradle_layout(self) -> None:
        gradle = self.app_dir / "build.gradle.kts"
        original = 'android {\n    defaultConfig()\n}\n'
        gradle.write_text(original, encoding="utf-8")

        self.assertEqual(configure(self.root), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_requires_exactly_one_app_gradle_file(self) -> None:
        (self.app_dir / "build.gradle.kts").write_text(
            'android {\n    defaultConfig {\n    }\n}\n',
            encoding="utf-8",
        )
        (self.app_dir / "build.gradle").write_text(
            'android {\n    defaultConfig {\n    }\n}\n',
            encoding="utf-8",
        )

        self.assertEqual(configure(self.root), 1)


if __name__ == "__main__":
    unittest.main()
