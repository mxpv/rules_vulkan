<p align="center">
  <img src="docs/logo.png" />
</p>

# rules_vulkan

[![CI](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/mxpv/rules_vulkan)](./LICENSE)
![Release](https://img.shields.io/github/v/release/mxpv/rules_vulkan)

`rules_vulkan` is a set of [Bazel](https://bazel.build) rules for integrating the [Vulkan SDK](https://vulkan.lunarg.com/)
into your builds. It streamlines downloading, installing, and using Vulkan SDKs across major platforms.

- [Documentation](./docs/index.md)
  + [glsl_shader](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#glsl_shader)
  + [hlsl_shader](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#hlsl_shader)
  + [slang_shader](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#slang_shader)
  + [spirv_cross](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#spirv_cross)
  + [shader_group](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#shader_group)
  + [download_sdk](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#download_sdk)
  + [local_sdk](./docs/index.md#local_sdk)
- [Download SDKs](https://vulkan.lunarg.com)

## Features
- Fully automated SDK installation.
- Maintains a list of [currently available](./vulkan/private/versions.bzl) SDK versions on `LunarG` with automated [nightly updates](https://github.com/mxpv/rules_vulkan/actions/workflows/update.yml).
- Toolchains and rules for [`GLSL`](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#glsl_shader), [`HLSL`](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#hlsl_shader), and [`Slang`](https://github.com/mxpv/rules_vulkan/blob/main/docs/index.md#slang_shader).
- Supports optional SDK components such as [Volk](https://github.com/zeux/volk) and [VMA](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator).
- Unit and integration tests on CI.
- Available on [BCR](https://registry.bazel.build/modules/rules_vulkan).
- A nice-looking AI-generated logo!


## :beginner: Getting started

To get started, you’ll need to fetch the Vulkan SDK and register the toolchains.
Add the following to your `MODULE.bazel` file:

```bazel
bazel_dep(name = "rules_vulkan", version = "0.1")

vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")

vulkan_sdk.toolchain(version = "1.4.313")
use_repo(vulkan_sdk, "vulkan_sdk_1.4.313")

register_toolchains("@vulkan_sdk_1.4.313//:all")
```

Then use it in your `BUILD` files:

```bazel
load("@rules_vulkan//vulkan:defs.bzl", "hlsl_shader", "glsl_shader")

hlsl_shader(
    name = "hello_hlsl",
    src = "shader.hlsl",
    entry = "CSMain",
    target = "cs_6_0",
    opts = ["-spirv"],
    hdrs = [":common_headers"],
)

glsl_shader(
    name = "hello_glsl",
    src = "shader.glsl",
    stage = "comp",
)

cc_binary(
    name = "app",
    srcs = ["main.c"],
    data = [":hello_hlsl", ":hello_glsl"],
    deps = ["@vulkan_sdk_1.4.313//:vulkan"],
)

# Since the SDK repo exports all binaries, you can manually wrap any SDK binary not directly exposed
native_binary(
    name = "spirv_cross",
    src = select({
        "@platforms//os:windows": "@vulkan_sdk_1.4.313//:sdk/Bin/spirv-cross.exe",
        "//conditions:default": "@vulkan_sdk_1.4.313//:sdk/bin/spirv-cross",
    }),
)

```

> [!WARNING]
> This project is under active development and no API stability is guaranteed until `1.0`. Expect breaking changes
> during upgrades. Breaking changes are marked with the
> [`breaking`](https://github.com/mxpv/rules_vulkan/pulls?q=is%3Apr+label%3Abreaking+is%3Aclosed) label on pull requests.

### Using an installed SDK

To use a local Vulkan SDK, set `VULKAN_SDK` to the SDK root and register it in
`MODULE.bazel` with the same repository name your BUILD files use:

```bazel
vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")
vulkan_sdk.local(name = "vk_sdk", version = "1.4.313")
use_repo(vulkan_sdk, "vk_sdk")
register_toolchains("@vk_sdk//:all")
```

An explicit path takes precedence over `VULKAN_SDK`, for example
`vulkan_sdk.local(name = "vk_sdk", path = "C:/VulkanSDK/1.4.313.0")`.
Point to the directory containing the SDK headers, libraries and tools, such as
`<version>/x86_64` on Linux or `<version>/macOS` on macOS.

The optional `version` checks the installed SDK. Use three components to check
the Vulkan header version. A fourth component also requires the exact SDK
release in LunarG's `components.xml` installer metadata. Omit `version` to
accept any compatible installation. Bazel tracks local SDK inputs, but the
contents depend on the host. Use `vulkan_sdk.toolchain` for a pinned download.

The local rule checks for the Vulkan headers, loader library, `glslc`, `dxc`,
`slangc` and `spirv-cross`. It exposes `:volk` and `:vma_headers` when installed.
On Windows, applications use the system-provided `vulkan-1.dll`. A missing or
incomplete SDK fails the build without downloading or modifying the SDK.

### ⚡ Direct Binary Invocation

You can invoke SDK binaries directly using their pre-configured targets:

```bash
bazelisk run @vk_sdk//:spirv_cross -- --help
bazelisk run @vk_sdk//:glslc -- --version
bazelisk run @vk_sdk//:dxc -- --version
bazelisk run @vk_sdk//:slangc -- -h
```

Refer to `e2e` project [here](./e2e/smoke/BUILD) for a more complete setup.

## License

The project itself is licensed under [`Apache 2.0`](./LICENSE) license.

> [!NOTE]
> This project downloads packages from LunarG, please ensure you comply with their license terms.

