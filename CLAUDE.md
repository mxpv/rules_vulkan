# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

`rules_vulkan` is a set of Bazel rules for integrating the Vulkan SDK into builds. It automates downloading,
installing, and using Vulkan SDKs across Windows, Linux, and macOS platforms. The rules support compiling GLSL,
HLSL, and Slang shaders, plus spirv-cross transpilation.

## Common Commands

### Build and Test
- `bazelisk test --build_tests_only //vulkan/tests/... //tools:all` - Run unit tests
- `bazelisk run :app --verbose_failures` - Run the e2e smoke test (from e2e/smoke directory)
- `bazelisk build //...` - Build all targets

### Linting and Formatting
- `bazelisk run //tools:lint` - Check Bazel file formatting (lint mode)
- `bazelisk run //tools:fmt` - Format Bazel files with buildifier
- `bazelisk run //tools:gazelle` - Update Gazelle-generated bzl_library targets

### Documentation
- `bazelisk build //tools:docs` - Generate the API reference in `bazel-bin/tools/index.md`

### SDK Version Updates
- `bazelisk run //tools:update_versions` - Fetch latest Vulkan SDK versions and update versions.json incrementally
- The script checks each platform's catalog and fetches checksums for new or incomplete packages.
- Check for changes in versions.json - if there are changes, create a PR with the updates
- If no changes, report "no new versions available" and specify the latest currently available version

## Architecture

### Core Components

**Vulkan SDK Management**: The `vulkan_sdk` module extension handles automatic SDK download and installation. It
creates two repositories per SDK. An internal one (`vulkan/private/sdk.bzl`) holds the files, which Bazel can share
between Linux workspaces. The public one links to it and generates targets and absolute paths. Available SDK versions
are maintained in `vulkan/private/versions.json` (updated via `tools/update_versions.py`). The JSON file maps known
Vulkan SDK versions available on the LunarG website to their download URLs and checksums. The module extension reads
this file directly using `ctx.read()`.

**Shader Compilation Rules**:
- `glsl_shader` - Compiles GLSL shaders using glslc
- `hlsl_shader` - Compiles HLSL shaders using DirectXShaderCompiler (dxc)
- `slang_shader` - Compiles Slang shaders using slangc
- `spirv_cross` - Transpiles SPIR-V to other shader languages
- `shader_group` - Groups multiple shaders together for packaging and metadata aggregation

**Toolchain System**: Uses Bazel toolchains to provide compiler binaries (dxc, glslc, slangc, spirv-cross) from the
downloaded SDK.

**Providers and Info**: `ShaderInfo` and `ShaderGroupInfo` providers carry metadata about compiled shaders for
building shader databases. `VulkanInfo` provider carries toolchain binaries (dxc, glslc, slangc, spirv-cross) and
environment configuration.

### File Structure

- `vulkan/defs.bzl` - Main public API exports
- `vulkan/providers.bzl` - Provider definitions (ShaderInfo, ShaderGroupInfo, VulkanInfo)
- `vulkan/extensions.bzl` - Module extension for SDK management
- `vulkan/toolchains.bzl` - Toolchain definitions
- `vulkan/private/` - Implementation details for each shader compiler
- `vulkan/settings/` - Build settings for compiler-specific options (dxc_opts, glslc_opts, slangc_opts)
- `e2e/smoke/` - Integration test showcasing all features

## Guidelines

### Code Quality
- Write clean and idiomatic Starlark code following Bazel best practices
- All public APIs must include comprehensive documentation
- Always proofread and reword documentation or comments as needed for clarity and correctness
- Check for spelling errors and typos in code reviews
- Preserve existing comments during refactorings unless they no longer apply
- Avoid adding comments that describe removed code or reference past implementation details

### Documentation Guidelines
- Add new public symbols to the `//tools:docs_rules` target in `tools/BUILD`
- Wrap all documentation at 120 characters for readability
- Don't add trailing spaces at the end of lines
- Update source documentation comments in `.bzl` files instead of generated docs

### Commit Messages and PRs
- Use descriptive commit messages that explain the change and its purpose
- Wrap commit message bodies at 80 characters for readability
- PR titles are used to generate changelog, so they must be formatted accordingly and clearly describe the feature or fix
- **IMPORTANT**: Before making a commit, always run formatter and linter: `bazelisk run //tools:fmt` and `bazelisk run //tools:lint`
- **CRITICAL**: For PR descriptions, keep them concise and descriptive - limit to a couple of sentences that clearly explain the change. **NEVER** use structured formatting such as bullet points, sections like "Summary", "Test plan", "Changes", "Usage", or other elaborate formatting. Just write a simple paragraph describing what the change does.
- Don't add "Generated with [Claude Code](https://claude.ai/code)" to commit messages.
- Don't add "Co-Authored-By: Claude <noreply@anthropic.com>" to commit messages.

### Pre-Push Checklist
Before pushing code to the repository, ensure the following steps are completed:
1. Update Gazelle-generated bzl_library targets: `bazelisk run //tools:gazelle`
2. Run buildifier linter and formatter: `bazelisk run //tools:lint` and `bazelisk run //tools:fmt`
3. Execute e2e tests to verify functionality

## Documentation

The Docs workflow publishes the [API reference](https://mxpv.github.io/rules_vulkan/) to GitHub Pages
when its inputs change on `main`.

## Testing

The project has both unit tests (`vulkan/tests/`) and integration tests (`e2e/smoke/`). The CI runs tests across
Windows, Linux, and macOS with multiple Bazel versions (8.x and 9.x). BCR presubmit tests validate the module
works correctly when published to the Bazel Central Registry.
