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
        self.path.write_text("{}")
        self.version = "1.4.341.1"
        self.sdk = {"url": "sdk", "sha": "a" * 64}
        for target, value in [("VERSIONS_JSON_PATH", self.path), ("time.sleep", lambda _: None)]:
            stub = patch("update_versions." + target, value)
            stub.start()
            self.addCleanup(stub.stop)
        requests = patch("update_versions.urllib.request.urlopen")
        self.request = requests.start()
        self.addCleanup(requests.stop)

    def test_rate_limit_does_not_publish_partial_release(self):
        self.request.side_effect = [
            response([self.version]),
            response({"file": "linux.tar.xz", "sha": "a" * 64}),
            *[HTTPError("mirror", code, "", {}, None) for code in (403, 429, 503)],
        ]
        with self.assertRaises(HTTPError):
            updater.main()
        self.assertEqual(self.request.call_count, 5)
        self.assertEqual(self.path.read_text(), "{}")

    def test_repair_runtime_and_reuse_complete_records(self):
        self.path.write_text(json.dumps({self.version: {"windows": self.sdk}}))
        self.request.side_effect = [
            response([self.version]),
            HTTPError("mirror", 404, "", {}, None),
            response({"file": "runtime.zip", "sha": "b" * 64}),
            response([self.version]),
        ]
        updater.main()
        package = json.loads(self.path.read_text())[self.version]["windows"]
        self.assertIn("/1.4.341.0/", package["runtime_url"])
        self.assertEqual(package["runtime_sha"], "b" * 64)
        updater.main()
        self.assertEqual(self.request.call_count, 4)

    def test_retry_missing_platforms(self):
        self.path.write_text(json.dumps({self.version: {"linux": self.sdk}}))
        self.request.side_effect = [
            response([self.version]),
            response({"file": "mac.zip", "sha": "c" * 64}),
            response({"ok": False, "title": "Not Found"}),
            response({"ok": False, "title": "Not Found"}),
        ]
        updater.main(retry_missing=True)
        self.assertEqual(set(json.loads(self.path.read_text())[self.version]), {"linux", "mac"})

    def test_bad_checksum_leaves_previous_file_intact(self):
        self.request.side_effect = [response([self.version]), response({"file": "linux.tar.xz", "sha": ""})]
        with self.assertRaises(ValueError):
            updater.main()
        self.assertEqual(self.path.read_text(), "{}")


if __name__ == "__main__":
    unittest.main()
