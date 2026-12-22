"""
Test suite for version utility functions.
"""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:common.bzl", "resolve_includes")
load("//vulkan/private:resolve.bzl", "PLATFORMS", "normalize_version", "resolve_cpu", "resolve_download")

def _normalize_version_test_impl(ctx):
    env = unittest.begin(ctx)

    # 3 components: should append .0
    asserts.equals(
        env,
        normalize_version("1.4.313"),
        "1.4.313.0",
        "Should append '.0' for 3-component version",
    )

    # 4 components: should stay as-is
    asserts.equals(
        env,
        normalize_version("1.4.313.0"),
        "1.4.313.0",
        "Should return as-is for 4-component version",
    )

    return unittest.end(env)

normalize_version_test = unittest.make(_normalize_version_test_impl)

def _windows(arch):
    return struct(name = "Windows", environ = {"PROCESSOR_ARCHITECTURE": arch})

def _platform_test_impl(ctx):
    env = unittest.begin(ctx)
    for arch, cpu in [("AMD64", "x86_64"), ("ARM64", "aarch64")]:
        asserts.equals(env, cpu, resolve_cpu(struct(os = _windows(arch))))
    return unittest.end(env)

_platform_test = unittest.make(_platform_test_impl)

def _resolve_download_test_impl(ctx):
    env = unittest.begin(ctx)
    urls = {"url": "sdk.exe", "sha": "1", "runtime_url": "runtime.zip", "runtime_sha": "2"}
    catalog = {
        "1.4.357.1": {"linux": urls},
        "1.4.313.0": {"warm": urls, "windows": dict(urls, sha = "")},
        "1.4.99.0": {"warm": urls},
    }

    def resolve(arch, version, skip_runtime = False, mirrors = {}):
        repo = struct(os = _windows(arch), read = lambda _: json.encode(catalog))
        return resolve_download(repo, struct(
            version = version,
            windows_components = ["volk"],
            windows_skip_runtime = skip_runtime,
            **{host: mirrors.get(host, {}) for host in PLATFORMS},
        ))

    expected = {"components": ["volk"], "error": "", "host": "windows_arm64", "version": "1.4.313.0"}
    asserts.equals(env, dict(expected, **urls), resolve("ARM64", "1.4.313"))
    asserts.equals(env, dict(expected, url = "sdk.exe", sha = "1"), resolve("ARM64", "1.4.313.0", skip_runtime = True))

    # The latest version for this platform, which is older than the latest one in the catalog.
    asserts.equals(env, resolve("ARM64", "1.4.313.0"), resolve("ARM64", "latest"))
    mirrored = resolve("ARM64", "latest", mirrors = {"windows_arm64": urls})
    asserts.true(env, mirrored["error"].startswith("Custom SDK downloads require an exact version"))

    # Errors are returned, so that an unused SDK doesn't break the extension.
    asserts.equals(env, "Unsupported Vulkan SDK version: 1.4.313 .0", resolve("ARM64", "1.4.313 ")["error"])
    asserts.true(env, resolve("AMD64", "1.4.313")["error"].endswith("is missing sha"))
    return unittest.end(env)

_resolve_download_test = unittest.make(_resolve_download_test_impl)

def _external_includes_test_impl(ctx):
    env = unittest.begin(ctx)
    shader = struct(
        label = struct(workspace_root = "external/lib", package = "shaders"),
        bin_dir = struct(path = "bazel-out/cfg/bin"),
        attr = struct(includes = ["common"]),
        files = struct(hdrs = []),
    )
    asserts.equals(env, [
        "external/lib/shaders/common",
        "bazel-out/cfg/bin/external/lib/shaders/common",
    ], resolve_includes(shader))
    return unittest.end(env)

_external_includes_test = unittest.make(_external_includes_test_impl)

def versions_test_suite(name):
    unittest.suite(name, normalize_version_test, _platform_test, _resolve_download_test, _external_includes_test)
