"""
Test suite for version utility functions.
"""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:common.bzl", "resolve_includes")
load("//vulkan/private:resolve.bzl", "normalize_version", "resolve_platform")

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

def _platform_test_impl(ctx):
    env = unittest.begin(ctx)
    for arch, expected in [
        ("AMD64", ("windows_amd64", "windows", "x86_64")),
        ("ARM64", ("windows_arm64", "warm", "aarch64")),
    ]:
        os = struct(name = "Windows", environ = {"PROCESSOR_ARCHITECTURE": arch})
        asserts.equals(env, expected, resolve_platform(struct(os = os)))
    return unittest.end(env)

_platform_test = unittest.make(_platform_test_impl)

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
    unittest.suite(name, normalize_version_test, _platform_test, _external_includes_test)
