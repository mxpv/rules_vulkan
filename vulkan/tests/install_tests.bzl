"""Tests for Windows SDK registration cleanup using a fake registry."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:install.bzl", "cleanup_windows_sdk", "mirror_downloads")

_ROOT = "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall"
_KEY = _ROOT + "\\{12345678-90ab-cdef-1234-567890abcdef}"
_SDK = "C:\\Build Cache\\external\\vk_sdk\\sdk"

def _cleanup_test_impl(ctx):
    env = unittest.begin(ctx)
    registration = {
        "DisplayName": "Vulkan SDK",
        "DisplayVersion": "1.4.341.0",
        "Publisher": "LunarG Inc.",
        "InstallLocation": _SDK,
    }
    versioned_key = _ROOT + "\\{ABCDEF01-2345-6789-ABCD-EF0123456789}"
    entries = {
        _KEY: registration,
        versioned_key: dict(registration, DisplayName = "Vulkan SDK 1.4.341.0", InstallLocation = _SDK.lower()),
        _ROOT: registration,
        _KEY + "\\child": registration,
        _KEY.replace("HKEY_CURRENT_USER", "HKEY_LOCAL_MACHINE"): registration,
        _ROOT + "\\OtherApp": registration,
        _KEY.replace("90ab", "0001"): dict(registration, InstallLocation = _SDK + "-other"),
        _KEY.replace("90ab", "0002"): dict(registration, InstallLocation = _SDK + "\\child"),
        _KEY.replace("90ab", "0003"): dict(registration, Publisher = "Other publisher"),
        _KEY.replace("90ab", "0004"): dict(registration, DisplayName = "Vulkan SDK Tools"),
        _KEY.replace("90ab", "0005"): dict(registration, InstallLocation = None),
        _KEY.replace("90ab", "0006"): dict(registration, InstallLocation = _SDK + "\r\nunexpected value"),
        _KEY.replace("90ab", "0007"): dict(registration, DisplayName = "Vulkan SDK Tools", DisplayVersion = "Tools"),
        _KEY.replace("90ab", "0008"): dict(registration, InstallLocation = _SDK + " "),
    }
    deleted = []

    def execute(cmd):
        if cmd[1] == "delete":
            deleted.append(cmd)
            return struct(return_code = 0)
        if cmd[2] == _ROOT and cmd[3] == "/s":
            asserts.equals(env, ["/s", "/f", _SDK, "/d", "/e"], cmd[3:])
            return struct(return_code = 0, stdout = "\r\n".join(entries.keys()))
        key, name = cmd[2], cmd[4]
        value = entries[key].get(name)
        if value == None:
            return struct(return_code = 1)
        return struct(return_code = 0, stdout = "\r\n{}\r\n    {}    REG_SZ    {}\r\n".format(key, name, value))

    cleanup_windows_sdk(struct(execute = execute), _SDK)
    asserts.equals(env, [["reg", "delete", key, "/f"] for key in [_KEY, versioned_key]], deleted)
    return unittest.end(env)

_cleanup_test = unittest.make(_cleanup_test_impl)

def _mirror_test_impl(ctx):
    env = unittest.begin(ctx)
    for platform in ["linux", "mac", "windows", "warm"]:
        urls = {platform: "sdk"}
        checksums = {platform: "sdk_sha"}
        sdk = {"url": "sdk", "sha": "sdk_sha"}
        if platform in ["windows", "warm"]:
            asserts.equals(env, sdk, mirror_downloads(platform, urls, checksums, True))
            urls[platform + "_runtime"] = "runtime"
            checksums[platform + "_runtime"] = "rt_sha"
            sdk.update(runtime_url = "runtime", runtime_sha = "rt_sha")
        asserts.equals(env, sdk, mirror_downloads(platform, urls, checksums, False))
    return unittest.end(env)

_mirror_test = unittest.make(_mirror_test_impl)

def install_tests(name):
    unittest.suite(name, _cleanup_test, _mirror_test)
