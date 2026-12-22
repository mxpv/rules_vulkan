"""Tests for local SDKs, mirrors and Windows registration cleanup."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:install.bzl", "header_version", "inspect_local_sdk", "macos_icds", "vulkan_env")
load("//vulkan/private:resolve.bzl", "mirror_downloads")
load("//vulkan/private:sdk.bzl", "cleanup_windows_sdk")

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
    platforms = ["linux_amd64", "darwin_amd64", "darwin_arm64", "windows_amd64", "windows_arm64"]
    mirrors = {host: {} for host in platforms}
    mirrors["version"] = "1.4.313"
    asserts.equals(env, (None, None), mirror_downloads("linux_amd64", struct(**mirrors)))

    for host in platforms:
        mirrors[host] = {"url": host + ".url", "sha": host + ".sha"}
    for host in platforms:
        asserts.equals(env, (mirrors[host], None), mirror_downloads(host, struct(**mirrors)))
    return unittest.end(env)

_mirror_test = unittest.make(_mirror_test_impl)

def _fake_sdk(files):
    """Returns a fake SDK root whose files exist while listed in `files`, and records watched paths."""
    watched = []

    def get_child(path):
        return struct(name = path, exists = path in files)

    def watch(path):
        watched.append(path.name)

    return struct(sdk = struct(get_child = get_child), watch = watch, watched = watched)

def _local_sdk_test_impl(ctx):
    env = unittest.begin(ctx)
    files = [
        "include/vulkan/vulkan.h",
        "include/vulkan/vulkan_core.h",
        "bin/dxc",
        "bin/glslc",
        "bin/slangc",
        "bin/spirv-cross",
        "lib/libvulkan.so",
    ]
    fake = _fake_sdk(files)
    watched = fake.watched

    def inspect(os):
        return inspect_local_sdk(struct(os = struct(name = os), watch = fake.watch), fake.sdk)

    linux = inspect("Linux")
    asserts.equals(env, [], linux.missing)
    asserts.false(env, linux.has_volk)
    asserts.false(env, linux.has_vma)
    asserts.true(env, "include/vulkan/vulkan_core.h" in watched)
    asserts.true(env, "include/vma/vk_mem_alloc.h" in watched)

    # The Linux loader has its own directory since SDK 1.4.350.
    files.remove("lib/libvulkan.so")
    asserts.equals(env, ["lib/libvulkan.so"], inspect("Linux").missing)
    files.append("lib/VulkanLoader/lib/libvulkan.so")
    asserts.equals(env, [], inspect("Linux").missing)

    files.extend(["include/vma/vk_mem_alloc.h", "include/volk/volk.h"])
    mac = inspect("Mac OS X")
    asserts.equals(env, ["lib/libvulkan.dylib"], mac.missing)
    asserts.true(env, mac.has_vma)
    asserts.false(env, mac.has_volk)

    files.extend(["Bin/dxc.exe", "Bin/glslc.exe", "Bin/slangc.exe", "Lib/volk.lib", "Lib/vulkan-1.lib"])
    windows = inspect("Windows")
    asserts.equals(env, ["Bin/spirv-cross.exe"], windows.missing)
    asserts.true(env, windows.has_volk)
    return unittest.end(env)

_local_sdk_test = unittest.make(_local_sdk_test_impl)

def _header_version_test_impl(ctx):
    env = unittest.begin(ctx)
    header = """#define VK_HEADER_VERSION 313
#define VK_HEADER_VERSION_COMPLETE VK_MAKE_API_VERSION(0, 1, 4, VK_HEADER_VERSION)
"""
    asserts.equals(env, "1.4.313", header_version(header))
    asserts.equals(env, "1.4.341", header_version(header.replace("313", "341")))
    asserts.equals(env, None, header_version("#define VK_HEADER_VERSION 313"))
    return unittest.end(env)

_header_version_test = unittest.make(_header_version_test_impl)

def _macos_icd_test_impl(ctx):
    env = unittest.begin(ctx)
    molten = "share/vulkan/icd.d/MoltenVK_icd.json"
    kosmic = "share/vulkan/icd.d/libkosmickrisp_icd.json"
    for files, selected in [
        ([], None),
        ([molten], molten),
        ([kosmic], kosmic),
        ([molten, kosmic], kosmic),
    ]:
        for local in [False, True]:
            fake = _fake_sdk(files)
            repo = struct(path = lambda name: "/" + name, watch = fake.watch)
            icds = macos_icds(repo, fake.sdk, local = local)
            asserts.equals(env, "/sdk/" + molten if molten in files else None, icds.get("moltenvk"))
            asserts.equals(env, "/sdk/" + kosmic if kosmic in files else None, icds.get("kosmickrisp"))
            driver = vulkan_env("macos", "/sdk", icds).get("VK_ADD_DRIVER_FILES")
            asserts.equals(env, "/sdk/" + selected if selected else None, driver)
            asserts.equals(env, sorted([kosmic, molten]) if local else [], sorted(fake.watched))
    return unittest.end(env)

_macos_icd_test = unittest.make(_macos_icd_test_impl)

def _vulkan_env_test_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, {
        "VULKAN_SDK": "C:/Vulkan SDK",
        "VK_ADD_LAYER_PATH": "C:/Vulkan SDK/Bin",
    }, vulkan_env("windows", "C:/Vulkan SDK"))
    asserts.equals(env, {
        "VULKAN_SDK": "/sdk",
        "VK_ADD_LAYER_PATH": "/sdk/share/vulkan/explicit_layer.d",
        "LD_LIBRARY_PATH": "/sdk/lib/VulkanLoader/lib:/sdk/lib",
    }, vulkan_env("linux", "/sdk"))
    asserts.equals(env, {
        "VULKAN_SDK": "/sdk",
        "VK_ADD_LAYER_PATH": "/sdk/share/vulkan/explicit_layer.d",
    }, vulkan_env("macos", "/sdk"))
    return unittest.end(env)

_vulkan_env_test = unittest.make(_vulkan_env_test_impl)

def install_tests(name):
    unittest.suite(name, _cleanup_test, _mirror_test, _local_sdk_test, _header_version_test, _macos_icd_test, _vulkan_env_test)
