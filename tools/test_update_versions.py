"""Offline tests for the SDK version updater."""

import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from urllib.error import HTTPError

import update_versions as updater


def response(data):
    return io.BytesIO(json.dumps(data).encode())


class UpdateTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "versions.json"
        self.base = "1.4.341.0"
        self.version = "1.4.341.1"
        self.sdk = {"url": "sdk", "sha": "a" * 64}
        self.windows = {**self.sdk, "runtime_url": "x64.zip", "runtime_sha": "b" * 64}
        self.arm = {**self.sdk, "runtime_url": "arm.zip", "runtime_sha": "c" * 64}
        self.cache = {
            self.base: {"linux": self.sdk, "mac": self.sdk, "windows": self.windows, "warm": self.arm},
            "_latest_version": self.base,
        }
        self.path.write_text(json.dumps(self.cache))
        self.enterContext(patch.object(updater, "VERSIONS_JSON_PATH", self.path))
        self.sleep = self.enterContext(patch("update_versions.time.sleep"))
        self.request = self.enterContext(patch("update_versions.urllib.request.urlopen"))

    def catalogs(self, *updated):
        return [
            response([self.version, self.base] if platform in updated else [self.base])
            for platform in updater.PLATFORMS
        ]

    def test_unchanged_only_reads_catalogs(self):
        self.request.side_effect = self.catalogs()
        with patch.object(Path, "replace") as replace:
            updater.main()
            replace.assert_not_called()
        self.assertEqual(
            [call.args[0].full_url for call in self.request.call_args_list],
            [f"https://vulkan.lunarg.com/sdk/versions/{p}.json" for p in updater.PLATFORMS],
        )

    def test_late_platform_only_queries_new_package(self):
        self.cache[self.version] = {"linux": self.sdk}
        self.path.write_text(json.dumps(self.cache))
        self.request.side_effect = [
            *self.catalogs("linux", "mac"),
            response({"file": "mac.zip", "sha": "c" * 64}),
        ]
        updater.main()
        result = json.loads(self.path.read_text())
        self.assertEqual(list(result), [self.version, self.base, "_latest_version"])
        self.assertEqual(result["_latest_version"], self.version)
        self.assertEqual(set(result[self.version]), {"linux", "mac"})
        self.assertEqual(result[self.version]["linux"], self.sdk)
        self.assertTrue(result[self.version]["mac"]["url"].endswith("/mac/mac.zip"))
        self.assertEqual(self.request.call_count, 5)

    def test_repair_runtime_and_reuse_matching_base(self):
        self.cache[self.version] = {"windows": self.sdk, "warm": self.sdk}
        self.path.write_text(json.dumps(self.cache))
        self.request.side_effect = [
            *self.catalogs("windows", "warm"),
            HTTPError("mirror", 404, "", {}, None),
            response({"ok": False, "title": "Not Found"}),
        ]
        updater.main()
        result = json.loads(self.path.read_text())
        self.assertEqual(result[self.version], {"windows": self.windows, "warm": self.arm})
        self.assertEqual(self.request.call_count, 6)

    def test_prefer_patch_runtime(self):
        self.request.side_effect = [
            *self.catalogs("windows"),
            response({"file": "windows.exe", "sha": "d" * 64}),
            response({"file": "runtime.zip", "sha": "e" * 64}),
        ]
        updater.main()
        package = json.loads(self.path.read_text())[self.version]["windows"]
        self.assertIn("/1.4.341.1/", package["runtime_url"])
        self.assertEqual(package["runtime_sha"], "e" * 64)

    def test_fetch_runtime_when_base_sdk_is_unlisted(self):
        self.request.side_effect = [
            response([self.base]), response([self.base]), response([self.version]), response([self.base]),
            response({"file": "windows.exe", "sha": "d" * 64}),
            HTTPError("mirror", 404, "", {}, None),
            response({"file": "runtime.zip", "sha": "e" * 64}),
        ]
        updater.main()
        package = json.loads(self.path.read_text())[self.version]["windows"]
        self.assertIn("/1.4.341.0/", package["runtime_url"])

    def test_rate_limit_does_not_publish_partial_release(self):
        self.request.side_effect = [
            *self.catalogs("linux", "mac"),
            response({"file": "linux.tar.xz", "sha": "a" * 64}),
            *[HTTPError("mirror", code, "", {}, None) for code in (403, 429, 503)],
        ]
        with self.assertRaises(HTTPError):
            updater.main()
        self.assertEqual(self.request.call_count, 8)
        self.assertEqual(json.loads(self.path.read_text()), self.cache)

    def test_catalog_retry_after(self):
        self.request.side_effect = [
            HTTPError("mirror", 429, "", {"Retry-After": "12"}, None),
            *self.catalogs(),
        ]
        updater.main()
        self.sleep.assert_called_once_with(12)

    def test_retry_after_date_and_invalid_header(self):
        with patch("update_versions.time.time", return_value=10):
            self.assertEqual(updater.retry_delay("Thu, 01 Jan 1970 00:00:40 GMT", 0), 30)
        self.assertEqual(updater.retry_delay("invalid", 1), 2)

    def test_invalid_catalog_leaves_previous_file_intact(self):
        for data in ([], {"error": "unavailable"}, ["1.4"]):
            with self.subTest(data=data):
                self.request.side_effect = [response(data)]
                with self.assertRaises(ValueError):
                    updater.main()
                self.assertEqual(json.loads(self.path.read_text()), self.cache)

    def test_bad_checksum_leaves_previous_file_intact(self):
        for data in ({"file": "linux.tar.xz", "sha": ""}, {"ok": False, "title": "Not Found"}):
            with self.subTest(data=data):
                self.request.side_effect = [*self.catalogs("linux"), response(data)]
                with self.assertRaises(ValueError):
                    updater.main()
                self.assertEqual(json.loads(self.path.read_text()), self.cache)

    def test_legacy_windows_filenames(self):
        version = "1.4.309.0"
        self.assertEqual(updater.make_sdk_name("windows", version), "VulkanSDK-1.4.309.0-Installer.exe")
        self.assertEqual(updater.make_sdk_name("warm", version), "InstallVulkanARM64-1.4.309.0.exe")
        self.assertEqual(updater.make_rt_name("windows", version), "VulkanRT-1.4.309.0-Components.zip")
        self.assertEqual(updater.make_rt_name("warm", version), "VulkanRT-ARM64-1.4.309.0-Components.zip")


if __name__ == "__main__":
    unittest.main()
