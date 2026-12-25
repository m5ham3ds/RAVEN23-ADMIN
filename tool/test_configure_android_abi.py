"""Tests for selected Android ABI Gradle configuration."""

from pathlib import Path
import tempfile
import unittest

from configure_android_abi import SUPPORTED_ABIS, configure


KOTLIN_TEMPLATE = (
    'android {\n'
    '    namespace = "com.example.app"\n'
    '    defaultConfig {\n'
    '        applicationId = "com.example.app"\n'
    '    }\n'
    '    buildTypes {\n'
    '        release {\n'
    '            signingConfig = signingConfigs.getByName("debug")\n'
    '        }\n'
    '    }\n'
    '}\n'
)

GROOVY_TEMPLATE = (
    'android {\n'
    '    defaultConfig {\n'
    '        applicationId "com.example.app"\n'
    '    }\n'
    '    buildTypes {\n'
    '        release {\n'
    '            signingConfig signingConfigs.debug\n'
    '        }\n'
    '    }\n'
    '}\n'
)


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

    def test_kotlin_template_defaults_to_arm64_in_release(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        self.assertEqual(configure(self.root), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn(
            '            abiFilters.addAll(listOf("arm64-v8a"))',
            updated,
        )
        self.assertIn("            abiFilters.clear()", updated)
        self.assertNotIn("abiFilters", updated.split("defaultConfig {", 1)[1].split("buildTypes {", 1)[0])
        self.assertEqual(configure(self.root, verify_only=True), 0)

    def test_every_supported_abi_can_be_selected_in_kotlin(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        for abi in SUPPORTED_ABIS:
            with self.subTest(abi=abi):
                self.assertEqual(configure(self.root, abi), 0)
                updated = gradle.read_text(encoding="utf-8")
                self.assertIn(f'abiFilters.addAll(listOf("{abi}"))', updated)
                for other_abi in SUPPORTED_ABIS:
                    if other_abi != abi:
                        self.assertNotIn(
                            f'abiFilters.addAll(listOf("{other_abi}"))',
                            updated,
                        )
                self.assertEqual(configure(self.root, abi, verify_only=True), 0)

    def test_groovy_template_accepts_selected_abi_in_release(self) -> None:
        gradle = self.write_gradle("", GROOVY_TEMPLATE)
        self.assertEqual(configure(self.root, "x86_64"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn("abiFilters.addAll(['x86_64'])", updated)
        self.assertEqual(configure(self.root, "x86_64", verify_only=True), 0)

    def test_is_idempotent(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        self.assertEqual(configure(self.root), 0)
        original = gradle.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root), 0)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_switches_between_generated_abi_choices(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        self.assertEqual(configure(self.root, "arm64-v8a"), 0)
        self.assertEqual(configure(self.root, "armeabi-v7a"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertIn('abiFilters.addAll(listOf("armeabi-v7a"))', updated)
        self.assertNotIn('abiFilters.addAll(listOf("arm64-v8a"))', updated)

    def test_migrates_previous_default_config_filter_pair_to_release(self) -> None:
        original = KOTLIN_TEMPLATE.replace(
            '        applicationId = "com.example.app"\n',
            '        applicationId = "com.example.app"\n'
            '        ndk {\n'
            '            abiFilters.clear()\n'
            '            abiFilters.addAll(listOf("arm64-v8a"))\n'
            '        }\n',
        )
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "x86_64"), 0)
        updated = gradle.read_text(encoding="utf-8")
        default_part = updated.split("defaultConfig {", 1)[1].split("buildTypes {", 1)[0]
        release_part = updated.split("release {", 1)[1].split("\n        }", 1)[0]
        self.assertNotIn("abiFilters", default_part)
        self.assertIn('abiFilters.addAll(listOf("x86_64"))', release_part)

    def test_upgrades_legacy_arm64_filter_in_default_config(self) -> None:
        original = KOTLIN_TEMPLATE.replace(
            '        applicationId = "com.example.app"\n',
            '        applicationId = "com.example.app"\n'
            '        ndk {\n'
            '            abiFilters += listOf("arm64-v8a")\n'
            '        }\n',
        )
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "armeabi-v7a"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertNotIn("abiFilters +=", updated)
        self.assertIn('abiFilters.addAll(listOf("armeabi-v7a"))', updated)

    def test_upgrades_legacy_filter_in_release(self) -> None:
        original = KOTLIN_TEMPLATE.replace(
            '            signingConfig = signingConfigs.getByName("debug")\n',
            '            signingConfig = signingConfigs.getByName("debug")\n'
            '            ndk {\n'
            '                abiFilters += listOf("arm64-v8a")\n'
            '            }\n',
        )
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "x86_64"), 0)
        updated = gradle.read_text(encoding="utf-8")
        self.assertNotIn("abiFilters +=", updated)
        self.assertIn('abiFilters.addAll(listOf("x86_64"))', updated)

    def test_refuses_unknown_custom_filter_in_default_config(self) -> None:
        original = KOTLIN_TEMPLATE.replace(
            '        applicationId = "com.example.app"\n',
            '        applicationId = "com.example.app"\n'
            '        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }\n',
        )
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "x86_64"), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_refuses_unknown_custom_filter_in_release(self) -> None:
        original = KOTLIN_TEMPLATE.replace(
            '            signingConfig = signingConfigs.getByName("debug")\n',
            '            signingConfig = signingConfigs.getByName("debug")\n'
            '            ndk { abiFilters += listOf("arm64-v8a", "x86_64") }\n',
        )
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root, "x86_64"), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_rejects_unsupported_abi(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        original = gradle.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root, "x86"), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_verify_fails_when_release_filter_is_absent(self) -> None:
        gradle = self.write_gradle(".kts", KOTLIN_TEMPLATE)
        original = gradle.read_text(encoding="utf-8")
        self.assertEqual(configure(self.root, verify_only=True), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_rejects_unrecognized_gradle_layout(self) -> None:
        original = 'android {\n    defaultConfig()\n}\n'
        gradle = self.write_gradle(".kts", original)
        self.assertEqual(configure(self.root), 1)
        self.assertEqual(gradle.read_text(encoding="utf-8"), original)

    def test_requires_exactly_one_app_gradle_file(self) -> None:
        self.write_gradle(".kts", KOTLIN_TEMPLATE)
        self.write_gradle("", GROOVY_TEMPLATE)
        self.assertEqual(configure(self.root), 1)


if __name__ == "__main__":
    unittest.main()
