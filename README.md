<p align="center">
  <img src=".github/logo.png" />
</p>

# rules_vulkan

[![CI](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/mxpv/rules_vulkan)](./LICENSE)
![Release](https://img.shields.io/github/v/release/mxpv/rules_vulkan)

`rules_vulkan` is a set of [Bazel](https://bazel.build) rules for integrating the [Vulkan SDK](https://vulkan.lunarg.com/)
into your builds. It streamlines downloading, installing, and using Vulkan SDKs across major platforms.

- [Documentation](https://mxpv.github.io/rules_vulkan/)
  + [`glsl_shader`](https://mxpv.github.io/rules_vulkan/#glsl_shader) compiles GLSL shaders with `glslc`.
  + [`hlsl_shader`](https://mxpv.github.io/rules_vulkan/#hlsl_shader) compiles HLSL shaders to DXIL or SPIR-V with `dxc`.
  + [`slang_shader`](https://mxpv.github.io/rules_vulkan/#slang_shader) compiles Slang shaders with `slangc`.
  + [`spirv_cross`](https://mxpv.github.io/rules_vulkan/#spirv_cross) converts SPIR-V to GLSL, HLSL, MSL or reflection JSON.
  + [`spirv_opt`](https://mxpv.github.io/rules_vulkan/#spirv_opt) optimizes SPIR-V modules with `spirv-opt`.
  + [`spirv_val_test`](https://mxpv.github.io/rules_vulkan/#spirv_val_test) is a Bazel test target that runs `spirv-val` on SPIR-V modules.
  + [`shader_group`](https://mxpv.github.io/rules_vulkan/#shader_group) groups shaders, merges their metadata and packages them.
  + [`vulkan_sdk`](https://mxpv.github.io/rules_vulkan/#vulkan_sdk) is a module extension that downloads and installs Vulkan SDKs.
  + [`local_sdk`](https://mxpv.github.io/rules_vulkan/#local_sdk) imports a Vulkan SDK already installed on the machine.
- [Download SDKs](https://vulkan.lunarg.com)

## Features
- Fully automated SDK installation.
- Maintains a list of [currently available](./vulkan/private/versions.json) SDK versions on `LunarG` with automated [nightly updates](https://github.com/mxpv/rules_vulkan/actions/workflows/update.yml).
- Toolchains and rules for [`GLSL`](https://mxpv.github.io/rules_vulkan/#glsl_shader), [`HLSL`](https://mxpv.github.io/rules_vulkan/#hlsl_shader), and [`Slang`](https://mxpv.github.io/rules_vulkan/#slang_shader).
- The [Slang C++ API](./e2e/smoke/slang_test.cc) is available through `@vk_sdk//:slang` with `#include <slang/slang.h>`.
- Supports optional SDK components such as [Volk](https://github.com/zeux/volk) and [VMA](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator).
- CI runs unit and integration tests on Linux (x86_64), macOS (Apple silicon), and Windows (x64 and ARM64).
- Supports [KosmicKrisp](https://docs.mesa3d.org/drivers/kosmickrisp.html) and MoltenVK on macOS.
- Supports [pluggable Vulkan drivers](https://mxpv.github.io/rules_vulkan/#vulkan_sdk), including CPU drivers for CI.
- Available on [BCR](https://registry.bazel.build/modules/rules_vulkan).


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

### Using an unreleased revision

To use changes that are not yet published on BCR, pin a commit from GitHub in your `MODULE.bazel`. Overrides
apply only in the root module.

```bazel
bazel_dep(name = "rules_vulkan")
git_override(
    module_name = "rules_vulkan",
    remote = "https://github.com/mxpv/rules_vulkan.git",
    commit = "<commit SHA>",
)
```

### Compiling shaders

Each shader rule compiles one shader with the matching SDK compiler:

```bazel
load("@rules_vulkan//vulkan:defs.bzl", "glsl_shader", "hlsl_shader")

hlsl_shader(
    name = "hello_hlsl",
    src = "shader.hlsl",
    out = "compute.spv",
    entry = "CSMain",
    target = "cs_6_0",
    opts = ["-spirv"],
    hdrs = [":common_headers"],
)

glsl_shader(
    name = "hello_glsl",
    src = "shader.glsl",
    out = "hello_glsl.spv",
    stage = "comp",
)
```

For GLSL, you can omit `stage` when the filename identifies the shader stage,
as in `lighting.frag` or `lighting.frag.glsl`. An explicit `stage` takes precedence.

### Linking the SDK into applications

The SDK repository also provides C/C++ libraries. Depend on `:vulkan` to link the Vulkan loader, and list compiled
shaders in `data` to ship them with the application:

```bazel
load("@rules_cc//cc:cc_binary.bzl", "cc_binary")

cc_binary(
    name = "app",
    srcs = ["main.c"],
    data = [":hello_hlsl", ":hello_glsl"],
    deps = ["@vulkan_sdk_1.4.313//:vulkan"],
)
```

`:volk` and `:vma_headers` are available when the matching SDK components are installed.

> [!WARNING]
> This project is under active development and no API stability is guaranteed until `1.0`. Expect breaking changes
> during upgrades. Breaking changes are marked with the
> [`breaking`](https://github.com/mxpv/rules_vulkan/pulls?q=is%3Apr+label%3Abreaking+is%3Aclosed) label on pull requests.

### Sharing the SDK between workspaces

On Linux, workspaces can share one unpacked SDK through Bazel's
[repo contents cache](https://bazel.build/reference/command-line-reference#flag--repo_contents_cache).
Bazel 9 enables it by default. On Bazel 8.3 or later, set its location in `.bazelrc`:

```
common --repo_contents_cache=~/.cache/bazel-repo-contents
```

On Windows and macOS each workspace installs its own SDK, because the installers can download components that Bazel
can't verify.

### Using an installed SDK

Set `VULKAN_SDK` to the SDK root and register it in `MODULE.bazel`.

```bazel
vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")
vulkan_sdk.local(name = "vk_sdk", version = "1.4.313")
use_repo(vulkan_sdk, "vk_sdk")
register_toolchains("@vk_sdk//:all")
```

An explicit `path` overrides `VULKAN_SDK`. The optional `version` checks the
headers. A fourth component also checks the [SDK release](https://mxpv.github.io/rules_vulkan/#local_sdk).

### Optimizing and validating SPIR-V

Use `spirv_opt` to produce an optimized binary. Pass shader targets, SPIR-V
files or groups of SPIR-V shaders to `spirv_val_test`.

```bazel
load("@rules_vulkan//vulkan:defs.bzl", "spirv_opt", "spirv_val_test")

spirv_opt(
    name = "optimized",
    src = ":hello_hlsl",
    opts = ["-O", "--strip-debug"],
    target_env = "vulkan1.4",
)

spirv_val_test(
    name = "validate_shaders",
    srcs = [":hello_hlsl", ":optimized"],
    target_env = "vulkan1.4",
)
```

To run the [smoke example](./e2e/smoke/BUILD), start in the repository root.

```bash
cd e2e/smoke
bazel test //:validate_shaders --test_output=errors
```

### ⚡ Direct Binary Invocation

You can invoke SDK binaries directly using their pre-configured targets:

```bash
bazelisk run @vk_sdk//:spirv_cross -- --help
bazelisk run @vk_sdk//:spirv_opt -- --help
bazelisk run @vk_sdk//:spirv_val -- --help
bazelisk run @vk_sdk//:glslc -- --version
bazelisk run @vk_sdk//:dxc -- --version
bazelisk run @vk_sdk//:slangc -- -h
```

The SDK repository exports every file under `sdk/`, so you can wrap a tool that has no predefined target:

```bazel
load("@bazel_skylib//rules:native_binary.bzl", "native_binary")

native_binary(
    name = "spirv_dis",
    src = select({
        "@platforms//os:windows": "@vk_sdk//:sdk/Bin/spirv-dis.exe",
        "//conditions:default": "@vk_sdk//:sdk/bin/spirv-dis",
    }),
)
```

Refer to `e2e` project [here](./e2e/smoke/BUILD) for a more complete setup.

## License

The project itself is licensed under [`Apache 2.0`](./LICENSE) license.

> [!NOTE]
> This project downloads packages from LunarG, please ensure you comply with their license terms.

