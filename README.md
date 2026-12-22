<p align="center">
  <img src=".github/logo.png" />
</p>

# rules_vulkan

[![CI](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mxpv/rules_vulkan/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/mxpv/rules_vulkan)](./LICENSE)
![Release](https://img.shields.io/github/v/release/mxpv/rules_vulkan)

`rules_vulkan` is a set of [Bazel](https://bazel.build) rules for integrating the [Vulkan SDK](https://vulkan.lunarg.com/)
into your builds. They download and install the SDK on Linux, macOS and Windows, compile shaders, and link applications
with the SDK libraries.

> [!WARNING]
> This project is under active development and no API stability is guaranteed until `1.0`. Expect breaking changes
> during upgrades. Breaking changes are marked with the
> [`breaking`](https://github.com/mxpv/rules_vulkan/pulls?q=is%3Apr+label%3Abreaking+is%3Aclosed) label on pull requests.

## 📚 Documentation

See the [API reference](https://mxpv.github.io/rules_vulkan/) for all rules and options, and the
[smoke test](./e2e/smoke/BUILD) for a complete example.

- Shader compilation
  - [`glsl_shader`](https://mxpv.github.io/rules_vulkan/#glsl_shader) compiles GLSL shaders with `glslc`.
  - [`hlsl_shader`](https://mxpv.github.io/rules_vulkan/#hlsl_shader) compiles HLSL shaders to DXIL or SPIR-V with `dxc`.
  - [`slang_shader`](https://mxpv.github.io/rules_vulkan/#slang_shader) compiles Slang shaders with `slangc`.
  - [`shader_group`](https://mxpv.github.io/rules_vulkan/#shader_group) groups shaders, merges their metadata and packages them.
- SPIR-V tools
  - [`spirv_cross`](https://mxpv.github.io/rules_vulkan/#spirv_cross) converts SPIR-V to GLSL, HLSL, MSL or reflection JSON.
  - [`spirv_opt`](https://mxpv.github.io/rules_vulkan/#spirv_opt) optimizes SPIR-V modules with `spirv-opt`.
  - [`spirv_val_test`](https://mxpv.github.io/rules_vulkan/#spirv_val_test) runs `spirv-val` on SPIR-V modules as a Bazel test.
- SDK management
  - [`vulkan_sdk`](https://mxpv.github.io/rules_vulkan/#vulkan_sdk) is a module extension that downloads and installs Vulkan SDKs.
  - [`local_sdk`](https://mxpv.github.io/rules_vulkan/#local_sdk) imports a Vulkan SDK already installed on the machine.

## ✨ Features
- Fully automated SDK installation on all major platforms.
- Maintains a [list of SDK versions](./versions.json) available from LunarG, with [nightly updates](https://github.com/mxpv/rules_vulkan/actions/workflows/update.yml).
- The [Slang C++ API](./e2e/smoke/slang_test.cc) is available through `@vk_sdk//:slang`.
- Supports optional SDK components such as [Volk](https://github.com/zeux/volk) and [VMA](https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator).
- CI runs unit and integration tests on Linux (x86_64), macOS (Apple silicon), and Windows (x64 and ARM64).
- Supports [pluggable Vulkan drivers](https://mxpv.github.io/rules_vulkan/#vulkan_sdk), including [KosmicKrisp](https://docs.mesa3d.org/drivers/kosmickrisp.html) and MoltenVK on macOS.
- Available on [BCR](https://registry.bazel.build/modules/rules_vulkan).


## 🔰 Getting started

Requires Bazel 8 or later with Bzlmod.

Add the following to your `MODULE.bazel` file to download the Vulkan SDK and register its toolchains:

```bazel
bazel_dep(name = "rules_vulkan", version = "0.10.0")

vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")

vulkan_sdk.toolchain(name = "vk_sdk", version = "1.4.370")
use_repo(vulkan_sdk, "vk_sdk")

register_toolchains("@vk_sdk//:all")
```

### Using an unreleased revision

Pin a GitHub commit to use changes that are not published on BCR yet. `git_override` applies only in the root module.

```bazel
bazel_dep(name = "rules_vulkan")
git_override(
    module_name = "rules_vulkan",
    remote = "https://github.com/mxpv/rules_vulkan.git",
    commit = "<commit SHA>",
)
```

### Using a locally installed Vulkan SDK

Use `vulkan_sdk.local` instead of `vulkan_sdk.toolchain`:

```bazel
vulkan_sdk.local(
    name = "vk_sdk",
    path = "/opt/vulkan/1.4.370.0/x86_64",
)
```

`path` defaults to the `VULKAN_SDK` environment variable. Set the optional `version` to require a specific SDK version.

### Compiling shaders

Each shader language has its own rule:

```bazel
load("@rules_vulkan//vulkan:defs.bzl", "glsl_shader", "hlsl_shader", "slang_shader")

glsl_shader(
    name = "hello_glsl",
    src = "shader.comp",
)

hlsl_shader(
    name = "hello_hlsl",
    src = "shader.hlsl",
    entry = "CSMain",
    opts = ["-spirv"],
    target = "cs_6_0",
)

slang_shader(
    name = "hello_slang",
    srcs = ["shader.slang"],
    entry = "computeMain",
    profile = "glsl_450",
    stage = "compute",
    target = "spirv",
)
```

To pass the same options to every shader, use the global build settings in `.bazelrc`. Each flag adds one option:

```
build --flag_alias=dxc=@rules_vulkan//vulkan/settings:dxc_opts
build --flag_alias=glslc=@rules_vulkan//vulkan/settings:glslc_opts
build --flag_alias=slangc=@rules_vulkan//vulkan/settings:slangc_opts

build --dxc=-HV --dxc=2021
build --glslc=-g
build --slangc=-g
build:debug --dxc=-Od
```

Use these settings with care, because they apply to every shader in the build, including those from other modules:

- Set only options that suit all shaders, such as debug information or strictness. Keep entry points, stages, target
  profiles and output formats, such as `-spirv`, on the targets.
- Attributes and `opts` of a target take precedence, but some options cannot be overridden. For example, `dxc` rejects
  `-Zpr` if `-Zpc` is set globally.

### Linking the SDK into applications

The SDK repository also provides C/C++ libraries. Depend on `:vulkan` to link the Vulkan loader. List compiled shaders
in `data` to make them available to the application at run time:

```bazel
load("@rules_cc//cc:cc_binary.bzl", "cc_binary")
load("@vk_sdk//:env.bzl", "VULKAN_ENV")

cc_binary(
    name = "app",
    srcs = ["main.c"],
    data = [":hello_glsl", ":hello_hlsl", ":hello_slang"],
    env = VULKAN_ENV,
    deps = ["@vk_sdk//:vulkan"],
)
```

`VULKAN_ENV` tells the Vulkan loader where to find the SDK's validation layers. On macOS, it also sets a default driver.
Set `VK_DRIVER_FILES` to use another driver, such as a CPU driver on CI:

```bash
bazel test --test_env=VK_DRIVER_FILES=/path/to/driver.json //...
```

`:volk` and `:vma_headers` are available when the matching SDK components are installed.

### Optimizing and validating SPIR-V

`spirv_opt` optimizes a compiled shader. `spirv_val_test` validates shader targets, SPIR-V files and groups of SPIR-V
shaders.

```bazel
load("@rules_vulkan//vulkan:defs.bzl", "spirv_opt", "spirv_val_test")

spirv_opt(
    name = "optimized",
    src = ":hello_hlsl",
    opts = ["-O", "--strip-debug"],
    target_env = "vulkan1.4",
)

# Runs as part of `bazel test //...`.
spirv_val_test(
    name = "validate_shaders",
    srcs = [":hello_hlsl", ":optimized"],
    target_env = "vulkan1.4",
)
```

### Running SDK tools

Run the SDK command-line tools with `bazelisk run`:

```bash
bazelisk run @vk_sdk//:spirv_cross -- --help
bazelisk run @vk_sdk//:spirv_opt -- --help
bazelisk run @vk_sdk//:spirv_val -- --help
bazelisk run @vk_sdk//:glslc -- --version
bazelisk run @vk_sdk//:dxc -- --version
bazelisk run @vk_sdk//:slangc -- -h
```

### Sharing the SDK between workspaces

On Linux, workspaces can share one unpacked copy of a downloaded SDK. Bazel 9 does this by default. Bazel 8 requires
version 8.3 or later and this line in `.bazelrc`:

```
common --repo_contents_cache=~/.cache/bazel-repo-contents
```

## ⚖️ License

The project itself is licensed under [`Apache 2.0`](./LICENSE) license.

> [!NOTE]
> This project downloads packages from LunarG, please ensure you comply with their license terms.

