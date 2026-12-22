load("@bazel_skylib//rules:native_binary.bzl", "native_binary")
load("@rules_cc//cc:cc_import.bzl", "cc_import")
load("@rules_cc//cc:cc_library.bzl", "cc_library")
load("@rules_vulkan//vulkan:toolchains.bzl", "vulkan_toolchain")

package(default_visibility = ["//visibility:public"])

# Export SDK files to allow external wrappers.
exports_files(glob(["sdk/**"]))

# Direct bazel run invocations start outside the execution root.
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
    shared_library = None if _WINDOWS_SKIP_RUNTIME else "sdk/runtime/vulkan-1.dll",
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
            # Linux. The loader has its own directory since SDK 1.4.350.
            "sdk/lib/libvulkan*.so*",
            "sdk/lib/VulkanLoader/lib/libvulkan*.so*",
            # On macOS, libvulkan*.dylib would also link drivers such as libvulkan_kosmickrisp.dylib.
            "sdk/lib/libvulkan.dylib",
            "sdk/lib/libvulkan.*.dylib",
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

# Since SDK 1.4.335, slang.dll only forwards calls to slang-compiler.dll.
# buildifier: disable=constant-glob
_SLANG_DLL = "slang-compiler" if glob(
    ["sdk/Lib/slang-compiler.lib"],
    allow_empty = True,
) else "slang"

cc_import(
    name = "slang_dll",
    interface_library = "sdk/Lib/{}.lib".format(_SLANG_DLL),
    shared_library = "sdk/Bin/{}.dll".format(_SLANG_DLL),
    target_compatible_with = [
        "@platforms//os:windows",
    ],
)

cc_library(
    name = "slang",
    # Slang 2025.21 renamed the library. Prefer the versioned file so the
    # runtime loader finds the name recorded in the linked application.
    # buildifier: disable=constant-glob
    srcs = glob(
        [
            "sdk/lib/libslang-compiler.*.dylib",
            "sdk/lib/libslang-compiler.so.*",
        ],
        allow_empty = True,
    ) or glob(
        [
            "sdk/lib/libslang.dylib",
            "sdk/lib/libslang.so",
        ],
        allow_empty = True,
    ),
    hdrs = glob(
        ["sdk/include/slang/**/*.h"],
        allow_empty = True,
    ),
    strip_include_prefix = "sdk/include",
    deps = select({
        "@platforms//os:windows": [":slang_dll"],
        "//conditions:default": [],
    }),
)

#
# SDK compilers and tools
#

# Library names vary across SDK releases and platforms.
# buildifier: disable=constant-glob
_DXC_LIBS = glob(
    [
        "sdk/Bin/dxcompiler.dll",
        "sdk/Bin/dxil.dll",
        "sdk/lib/libdxcompiler*.so*",
        "sdk/lib/libdxcompiler*.dylib",
    ],
    allow_empty = True,
)

# buildifier: disable=constant-glob
_SLANG_LIBS = glob(
    [
        "sdk/Bin/slang.dll",
        "sdk/Bin/slang-*.dll",
        "sdk/lib/libslang*.so*",
        "sdk/lib/libslang*.dylib",
    ],
    allow_empty = True,
)

native_binary(
    name = "dxc",
    src = select({
        "@platforms//os:windows": "sdk/Bin/dxc.exe",
        "//conditions:default": "sdk/bin/dxc",
    }),
    data = _DXC_LIBS,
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
    data = _SLANG_LIBS + _DXC_LIBS,
    env = _SDK_ENV,
)

native_binary(
    name = "spirv_cross",
    src = select({
        "@platforms//os:windows": "sdk/Bin/spirv-cross.exe",
        "//conditions:default": "sdk/bin/spirv-cross",
    }),
)

# A local SDK may have only the compilers. Keep the other targets usable.
_SPIRV_TOOLS = {
    tool: glob(
        [
            "sdk/Bin/" + tool + ".exe",
            "sdk/bin/" + tool,
        ],
        allow_empty = True,
    )
    for tool in [
        "spirv-opt",
        "spirv-val",
    ]
}

[
    native_binary(
        name = tool.replace("-", "_"),
        src = files[0],
    )
    for tool, files in _SPIRV_TOOLS.items()
    if files
]

#
# Vulkan toolchain
#

vulkan_toolchain(
    name = "vulkan_sdk_{os}",
    dxc = ":dxc",
    env = select({
        "@platforms//os:windows": {"PATH": "$(REPOSITORY)/sdk/Bin"},
        "@platforms//os:linux": {"LD_LIBRARY_PATH": "$(REPOSITORY)/sdk/lib"},
        "@platforms//os:macos": {"DYLD_LIBRARY_PATH": "$(REPOSITORY)/sdk/lib"},
        "//conditions:default": {},
    }),
    glslc = ":glslc",
    slangc = ":slangc",
    spirv_cross = ":spirv_cross",
    spirv_opt = ":spirv_opt" if _SPIRV_TOOLS["spirv-opt"] else None,
    spirv_val = ":spirv_val" if _SPIRV_TOOLS["spirv-val"] else None,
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
