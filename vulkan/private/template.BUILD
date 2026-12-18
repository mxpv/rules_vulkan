load("@bazel_skylib//rules:native_binary.bzl", "native_binary")
load("@rules_cc//cc:cc_import.bzl", "cc_import")
load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_vulkan//vulkan:toolchains.bzl", "vulkan_toolchain")

package(default_visibility = ["//visibility:public"])

# Export SDK files to allow external wrappers.
exports_files(glob(["sdk/**"]))

_SDK_ENV = select({
    "@platforms//os:windows": {
        "PATH": "{sdk_root}/Bin",
    },
    "@platforms//os:linux": {
        "LD_LIBRARY_PATH": "{sdk_root}/lib",
    },
    "//conditions:default": {},
})

filegroup(
    name = "headers",
    srcs = glob([
        "sdk/include/**/*.h",
        "sdk/include/**/*.hpp",
    ]),
)

# buildifier: disable=no-effect
{vma_target}

# buildifier: disable=no-effect
{volk_target}

#
# Vulkan loader
#

cc_library(
    name = "vulkan_headers",
    hdrs = glob([
        "sdk/include/vk_video/**/*.h",
        "sdk/include/vulkan/**/*.h",
        "sdk/include/vulkan/**/*.hpp",
    ]),
    includes = ["sdk/include"],
)

_WINDOWS_SKIP_RUNTIME = {windows_skip_runtime}

cc_import(
    name = "vulkan_dll",
    interface_library = "sdk/Lib/vulkan-1.lib",
    shared_library = None if _WINDOWS_SKIP_RUNTIME else "vulkan-1.dll",
    system_provided = _WINDOWS_SKIP_RUNTIME,
    target_compatible_with = [
        "@platforms//os:windows",
    ],
)

# This uses workaround from https://github.com/bazelbuild/bazel/issues/4748
cc_library(
    name = "vulkan",
    # buildifier: disable=constant-glob
    srcs = glob(
        [
            # Linux
            "sdk/lib/libvulkan*.so*",
            # macOS
            "sdk/lib/libvulkan*.dylib",
        ],
        allow_empty = True,
    ),
    deps = [":vulkan_headers"] + select({
        "@platforms//os:windows": [":vulkan_dll"],
        "//conditions:default": [],
    }),
)

#
# Slang compiler library
#

cc_import(
    name = "slang_dll",
    interface_library = "sdk/Lib/slang.lib",
    shared_library = "sdk/Bin/slang.dll",
    target_compatible_with = [
        "@platforms//os:windows",
    ],
)

cc_library(
    name = "slang",
    # buildifier: disable=constant-glob
    srcs = glob(
        [
            # Linux
            "sdk/lib/libslang.so",
            # macOS
            "sdk/lib/libslang-compiler.*.dylib",
        ],
        allow_empty = True,
    ),
    deps = select({
        "@platforms//os:windows": [":slang_dll"],
        "//conditions:default": [],
    }),
)

#
# SDK compilers and tools
#

native_binary(
    name = "dxc",
    src = select({
        "@platforms//os:windows": "sdk/Bin/dxc.exe",
        "//conditions:default": "sdk/bin/dxc",
    }),
    env = _SDK_ENV,
)

native_binary(
    name = "glslc",
    src = select({
        "@platforms//os:windows": "sdk/Bin/glslc.exe",
        "//conditions:default": "sdk/bin/glslc",
    }),
)

native_binary(
    name = "slangc",
    src = select({
        "@platforms//os:windows": "sdk/Bin/slangc.exe",
        "//conditions:default": "sdk/bin/slangc",
    }),
    env = _SDK_ENV,
)

native_binary(
    name = "spirv_cross",
    src = select({
        "@platforms//os:windows": "sdk/Bin/spirv-cross.exe",
        "//conditions:default": "sdk/bin/spirv-cross",
    }),
)

#
# Vulkan toolchain
#

vulkan_toolchain(
    name = "vulkan_sdk_{os}",
    dxc = ":dxc",
    env = _SDK_ENV,
    glslc = ":glslc",
    slangc = ":slangc",
    spirv_cross = ":spirv_cross",
)

toolchain(
    name = "vulkan_sdk_{os}_toolchain",
    exec_compatible_with = [
        "@platforms//cpu:{cpu}",
        "@platforms//os:{os}",
    ],
    toolchain = ":vulkan_sdk_{os}",
    toolchain_type = "@rules_vulkan//vulkan:toolchain_type",
)
