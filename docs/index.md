<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Definitions for the Vulkan SDK Bazel rules.

<a id="glsl_shader"></a>

## glsl_shader

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "glsl_shader")

glsl_shader(<a href="#glsl_shader-name">name</a>, <a href="#glsl_shader-src">src</a>, <a href="#glsl_shader-hdrs">hdrs</a>, <a href="#glsl_shader-defines">defines</a>, <a href="#glsl_shader-includes">includes</a>, <a href="#glsl_shader-opts">opts</a>, <a href="#glsl_shader-stage">stage</a>, <a href="#glsl_shader-std">std</a>, <a href="#glsl_shader-target_env">target_env</a>, <a href="#glsl_shader-target_spv">target_spv</a>)
</pre>

Rule to compile GLSL shader.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="glsl_shader-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="glsl_shader-src"></a>src |  Input GLSL shader source to compile   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="glsl_shader-hdrs"></a>hdrs |  List of header file dependencies for shader compilation.<br><br>Each unique directory containing a header file automatically generates a `-I` flag, so the compiler can find headers included by filename (e.g. `#include "common.h"`). These files are also added as action inputs so that Bazel tracks them as dependencies and triggers rebuilds when they change.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="glsl_shader-defines"></a>defines |  List of macro defines   | List of strings | optional |  `[]`  |
| <a id="glsl_shader-includes"></a>includes |  List of include search directories, resolved relative to the package.<br><br>Each entry produces two `-I` flags:<br><br>- Source tree path (e.g. `foo/bar/common`) — for headers checked into the repository, when the include   path you need differs from the directory that `hdrs` would auto-derive. For example, with a header at   `pkg/common/nested/helper.h` and `#include "nested/helper.h"`, `hdrs` auto-derives   `-I pkg/common/nested` but you actually need `-I pkg/common`. Adding `includes = ["common"]` provides   that. - Bin directory path (e.g. `bazel-out/.../bin/foo/bar/common`) — same as above, but for headers generated   by other rules (e.g. `genrule`), which are placed under the output directory rather than the source   tree.<br><br>Paths are constructed by joining the package path with the entry value (e.g. an entry `"common"` in package `foo/bar` resolves to `foo/bar/common`).<br><br>Use this when the auto-derived paths from `hdrs` are not sufficient — for example, when the `#include` directive uses a path prefix that differs from the header file's immediate directory (e.g. `#include "subdir/header.h"` where the header is at `pkg/subdir/header.h` and `-I pkg` is needed).   | List of strings | optional |  `[]`  |
| <a id="glsl_shader-opts"></a>opts |  Additional arguments to pass to the compiler.<br><br>Flags from `//vulkan/settings:glslc_opts` are appended after these, so the global build setting takes precedence on conflicting flags.   | List of strings | optional |  `[]`  |
| <a id="glsl_shader-stage"></a>stage |  Shader stage (vertex, vert, fragment, frag, etc)   | String | required |  |
| <a id="glsl_shader-std"></a>std |  Version and profile for GLSL input files.<br><br>Possible values are concatenations of version and profile, e.g. `310es`, `450core`, etc.   | String | optional |  `""`  |
| <a id="glsl_shader-target_env"></a>target_env |  Set the target client environment, and the semantics of warnings and errors.<br><br>An optional suffix can specify the client version.   | String | optional |  `""`  |
| <a id="glsl_shader-target_spv"></a>target_spv |  Set the SPIR-V version to be used for the generated SPIR-V module.<br><br>The default is the highest version of SPIR-V required to be supported for the target environment. For example, default for `vulkan1.0` is `spv1.0`.   | String | optional |  `""`  |


<a id="hlsl_shader"></a>

## hlsl_shader

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "hlsl_shader")

hlsl_shader(<a href="#hlsl_shader-name">name</a>, <a href="#hlsl_shader-src">src</a>, <a href="#hlsl_shader-hdrs">hdrs</a>, <a href="#hlsl_shader-asm">asm</a>, <a href="#hlsl_shader-def_root_sig">def_root_sig</a>, <a href="#hlsl_shader-defines">defines</a>, <a href="#hlsl_shader-entry">entry</a>, <a href="#hlsl_shader-hash">hash</a>, <a href="#hlsl_shader-includes">includes</a>, <a href="#hlsl_shader-opts">opts</a>, <a href="#hlsl_shader-reflect">reflect</a>,
            <a href="#hlsl_shader-target">target</a>)
</pre>

Rule to compile HLSL shaders using DirectXShaderCompiler.

The target outputs `<name>.cso` by default, or `<name>.spv` when `-spirv` is passed via `opts` or the global
`//vulkan/settings:dxc_opts` build setting. Pass other DXC flags the same way — e.g. `-HV 2021` for HLSL version,
`-enable-16bit-types`, etc.

The default output is the compiled shader only. The `all_files` output group also contains the files requested
with `asm`, `reflect`, and `hash`, e.g. `bazel build //:shader --output_groups=all_files`.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="hlsl_shader-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="hlsl_shader-src"></a>src |  Input HLSL shader source file   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="hlsl_shader-hdrs"></a>hdrs |  List of header file dependencies for shader compilation.<br><br>Each unique directory containing a header file automatically generates a `-I` flag, so the compiler can find headers included by filename (e.g. `#include "common.h"`). These files are also added as action inputs so that Bazel tracks them as dependencies and triggers rebuilds when they change.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="hlsl_shader-asm"></a>asm |  Output assembly code listing file to the specified path (-Fc <file>)   | String | optional |  `""`  |
| <a id="hlsl_shader-def_root_sig"></a>def_root_sig |  Read root signature from a #define (-rootsig-define <value>)   | String | optional |  `""`  |
| <a id="hlsl_shader-defines"></a>defines |  List of macro defines   | List of strings | optional |  `[]`  |
| <a id="hlsl_shader-entry"></a>entry |  Entry point name   | String | optional |  `"main"`  |
| <a id="hlsl_shader-hash"></a>hash |  Output shader hash to the specified file (-Fsh <file>)   | String | optional |  `""`  |
| <a id="hlsl_shader-includes"></a>includes |  List of include search directories, resolved relative to the package.<br><br>Each entry produces two `-I` flags:<br><br>- Source tree path (e.g. `foo/bar/common`) — for headers checked into the repository, when the include   path you need differs from the directory that `hdrs` would auto-derive. For example, with a header at   `pkg/common/nested/helper.h` and `#include "nested/helper.h"`, `hdrs` auto-derives   `-I pkg/common/nested` but you actually need `-I pkg/common`. Adding `includes = ["common"]` provides   that. - Bin directory path (e.g. `bazel-out/.../bin/foo/bar/common`) — same as above, but for headers generated   by other rules (e.g. `genrule`), which are placed under the output directory rather than the source   tree.<br><br>Paths are constructed by joining the package path with the entry value (e.g. an entry `"common"` in package `foo/bar` resolves to `foo/bar/common`).<br><br>Use this when the auto-derived paths from `hdrs` are not sufficient — for example, when the `#include` directive uses a path prefix that differs from the header file's immediate directory (e.g. `#include "subdir/header.h"` where the header is at `pkg/subdir/header.h` and `-I pkg` is needed).   | List of strings | optional |  `[]`  |
| <a id="hlsl_shader-opts"></a>opts |  Additional arguments to pass to the DXC compiler.<br><br>Pass `-spirv` here (or globally via `//vulkan/settings:dxc_opts`) to emit SPIR-V; the rule detects the flag and selects the `.spv` output extension accordingly. Otherwise the rule emits `.cso` (DXIL).<br><br>Flags from `//vulkan/settings:dxc_opts` are appended after these, so the global build setting takes precedence on conflicting flags.   | List of strings | optional |  `[]`  |
| <a id="hlsl_shader-reflect"></a>reflect |  Output reflection to the specified file (-Fre <file>)   | String | optional |  `""`  |
| <a id="hlsl_shader-target"></a>target |  Target profile (e.g., cs_6_0, ps_6_0, etc.)   | String | required |  |


<a id="shader_group"></a>

## shader_group

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "shader_group")

shader_group(<a href="#shader_group-name">name</a>, <a href="#shader_group-deps">deps</a>, <a href="#shader_group-pkg_prefix">pkg_prefix</a>)
</pre>

`shader_group` is a rule to group multiple shaders together.

A `filegroup` forwards only files, so the `ShaderInfo` metadata of the shaders it wraps is lost. Bazel does not
plan to change this, because there is no generic way to merge several providers of the same type (see
[bazelbuild/bazel#8904](https://github.com/bazelbuild/bazel/issues/8904)). `shader_group` performs that merge
for shaders, which makes it possible to build shader libraries and databases.

The rule expects dependencies from shader compiler targets such as `hlsl_shader`, `glsl_shader`, `slang_shader`,
and `spirv_cross`. Shader groups can also depend on other shader groups, creating hierarchical structures. Each
`shader_group` accumulates ShaderInfo structures from all its dependencies and returns a ShaderGroupInfo provider
containing the collected shader information.

The group collects every output of its shaders: the compiled binary and any secondary outputs that a shader
declares in its `all_files` output group, such as reflection data, assembly listings, hashes, and depfiles.
Building the group builds all of these files.

Common use cases include:
- Grouping related shaders together (e.g. vertex + fragment shader pair).
- Building large shader libraries or databases. See the `e2e/smoke` example for implementation details.

**Example:**

```starlark
load("@rules_vulkan//vulkan:defs.bzl", "hlsl_shader", "glsl_shader", "shader_group")

hlsl_shader(
    name = "vertex_shader",
    src = "vertex.hlsl",
    entry = "VSMain",
    target = "vs_6_0",
)

glsl_shader(
    name = "fragment_shader",
    src = "fragment.glsl",
    stage = "frag",
)

shader_group(
    name = "graphics_shaders",
    deps = [
        ":vertex_shader",
        ":fragment_shader",
    ],
    pkg_prefix = "shaders/",
)
```

**Rules_pkg Integration:**

The `shader_group` rule integrates with `rules_pkg` for creating shader archives. It always provides
`PackageFilesInfo`, which `pkg_zip` and other packaging rules consume directly, so it can replace `pkg_files`
without listing each shader output by hand.

Each output is placed in the archive under its file name, inside `pkg_prefix` when one is set. Nested groups keep
the paths of their own package layout, under the outer group's prefix. The build fails if two different files
map to the same archive path; give the outputs distinct names or use different `pkg_prefix` values.

```starlark
load("@rules_pkg//:pkg.bzl", "pkg_zip")

pkg_zip(
    name = "shader_database",
    srcs = [":graphics_shaders"],  # All shaders will be placed in shaders/ subdirectory
    out = "shaders.zip",
)
```

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="shader_group-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="shader_group-deps"></a>deps |  List of shader targets to group together.<br><br>Accepts individual shader targets (HLSL, GLSL, Slang, or spirv_cross) and other `shader_group` targets for hierarchical grouping.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="shader_group-pkg_prefix"></a>pkg_prefix |  Subdirectory for the shader outputs in archives built with `rules_pkg`.   | String | optional |  `""`  |


<a id="slang_shader"></a>

## slang_shader

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "slang_shader")

slang_shader(<a href="#slang_shader-name">name</a>, <a href="#slang_shader-srcs">srcs</a>, <a href="#slang_shader-out">out</a>, <a href="#slang_shader-hdrs">hdrs</a>, <a href="#slang_shader-defines">defines</a>, <a href="#slang_shader-depfile">depfile</a>, <a href="#slang_shader-entry">entry</a>, <a href="#slang_shader-includes">includes</a>, <a href="#slang_shader-lang">lang</a>, <a href="#slang_shader-opts">opts</a>, <a href="#slang_shader-profile">profile</a>, <a href="#slang_shader-reflect">reflect</a>,
             <a href="#slang_shader-stage">stage</a>, <a href="#slang_shader-target">target</a>)
</pre>

Rule to compile Slang shaders.

The default output is the compiled shader only. The `all_files` output group also contains the files requested
with `reflect` and `depfile`, e.g. `bazel build //:shader --output_groups=all_files`.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="slang_shader-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="slang_shader-srcs"></a>srcs |  Slang input shader files   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |
| <a id="slang_shader-out"></a>out |  Specify a path where generated output should be written (-o <path>)   | String | optional |  `""`  |
| <a id="slang_shader-hdrs"></a>hdrs |  List of header file dependencies for shader compilation.<br><br>Each unique directory containing a header file automatically generates a `-I` flag, so the compiler can find headers included by filename (e.g. `#include "common.h"`). These files are also added as action inputs so that Bazel tracks them as dependencies and triggers rebuilds when they change.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="slang_shader-defines"></a>defines |  Insert a preprocessor macro   | List of strings | optional |  `[]`  |
| <a id="slang_shader-depfile"></a>depfile |  Save the source file dependency list in a file (-depfile <name>.dep)   | String | optional |  `""`  |
| <a id="slang_shader-entry"></a>entry |  Entry point name   | String | optional |  `""`  |
| <a id="slang_shader-includes"></a>includes |  List of include search directories, resolved relative to the package.<br><br>Each entry produces two `-I` flags:<br><br>- Source tree path (e.g. `foo/bar/common`) — for headers checked into the repository, when the include   path you need differs from the directory that `hdrs` would auto-derive. For example, with a header at   `pkg/common/nested/helper.h` and `#include "nested/helper.h"`, `hdrs` auto-derives   `-I pkg/common/nested` but you actually need `-I pkg/common`. Adding `includes = ["common"]` provides   that. - Bin directory path (e.g. `bazel-out/.../bin/foo/bar/common`) — same as above, but for headers generated   by other rules (e.g. `genrule`), which are placed under the output directory rather than the source   tree.<br><br>Paths are constructed by joining the package path with the entry value (e.g. an entry `"common"` in package `foo/bar` resolves to `foo/bar/common`).<br><br>Use this when the auto-derived paths from `hdrs` are not sufficient — for example, when the `#include` directive uses a path prefix that differs from the header file's immediate directory (e.g. `#include "subdir/header.h"` where the header is at `pkg/subdir/header.h` and `-I pkg` is needed).   | List of strings | optional |  `[]`  |
| <a id="slang_shader-lang"></a>lang |  Set source language for the shader (slang, hlsl, glsl, cpp, etc)   | String | optional |  `""`  |
| <a id="slang_shader-opts"></a>opts |  Additional arguments to pass to the compiler.<br><br>Flags from `//vulkan/settings:slangc_opts` are appended after these, so the global build setting takes precedence on conflicting flags.   | List of strings | optional |  `[]`  |
| <a id="slang_shader-profile"></a>profile |  Shader profile for code generation (sm_6_6, vs_6_6, glsl_460, etc)   | String | optional |  `""`  |
| <a id="slang_shader-reflect"></a>reflect |  Emit reflection data in JSON format to a file   | String | optional |  `""`  |
| <a id="slang_shader-stage"></a>stage |  Stage of an entry point function (vertex, pixel, compute, etc)   | String | optional |  `""`  |
| <a id="slang_shader-target"></a>target |  Format in which code should be generated (hlsl, dxil, dxil-asm, glsl, spirv, metal, metallib, etc). This field is optional when compiling to a Slang IR module with `-emit-ir`. When omitted, the `target` field in `ShaderInfo` will be `None`.   | String | optional |  `""`  |


<a id="spirv_cross"></a>

## spirv_cross

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "spirv_cross")

spirv_cross(<a href="#spirv_cross-name">name</a>, <a href="#spirv_cross-src">src</a>, <a href="#spirv_cross-out">out</a>, <a href="#spirv_cross-backend">backend</a>, <a href="#spirv_cross-entry">entry</a>, <a href="#spirv_cross-opts">opts</a>, <a href="#spirv_cross-stage">stage</a>)
</pre>

spirv-cross build target.

This rule allows invoking spirv-cross binary bundled with Vulkan SDK.

Accepts a standalone SPIR-V file or a shader target. The entry point and stage default to the values
in `ShaderInfo` when available. Otherwise, SPIRV-Cross selects them from the module.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="spirv_cross-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="spirv_cross-src"></a>src |  Input file   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="spirv_cross-out"></a>out |  Output artifact name. If not specified, will default to <name>.out   | String | optional |  `""`  |
| <a id="spirv_cross-backend"></a>backend |  Select backend for spirv-cross   | String | optional |  `""`  |
| <a id="spirv_cross-entry"></a>entry |  Use a specific entry point   | String | optional |  `""`  |
| <a id="spirv_cross-opts"></a>opts |  Additional arguments to pass to the spirv-cross binary   | List of strings | optional |  `[]`  |
| <a id="spirv_cross-stage"></a>stage |  Forces use of a certain shader stage   | String | optional |  `""`  |


<a id="spirv_opt"></a>

## spirv_opt

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "spirv_opt")

spirv_opt(<a href="#spirv_opt-name">name</a>, <a href="#spirv_opt-src">src</a>, <a href="#spirv_opt-out">out</a>, <a href="#spirv_opt-opts">opts</a>, <a href="#spirv_opt-target_env">target_env</a>)
</pre>

Run spirv-opt on a shader or standalone SPIR-V module.

Pass optimization flags in `opts`, for example `["-O", "--strip-debug"]`.
The output retains the shader's entry point, stage, defines and target.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="spirv_opt-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="spirv_opt-src"></a>src |  Input SPIR-V binary or shader target.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="spirv_opt-out"></a>out |  Output filename. Defaults to <name>.spv.   | String | optional |  `""`  |
| <a id="spirv_opt-opts"></a>opts |  Passes and flags for spirv-opt, in order.   | List of strings | optional |  `[]`  |
| <a id="spirv_opt-target_env"></a>target_env |  Target environment, for example vulkan1.3.   | String | optional |  `""`  |


<a id="spirv_val_test"></a>

## spirv_val_test

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "spirv_val_test")

spirv_val_test(<a href="#spirv_val_test-name">name</a>, <a href="#spirv_val_test-srcs">srcs</a>, <a href="#spirv_val_test-opts">opts</a>, <a href="#spirv_val_test-target_env">target_env</a>)
</pre>

Validate each distinct SPIR-V module with spirv-val at test time.

Shader groups contribute only their binaries. The test reports every
invalid module and fails if any validation fails.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="spirv_val_test-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="spirv_val_test-srcs"></a>srcs |  SPIR-V files, shader targets or groups containing only SPIR-V shaders.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |
| <a id="spirv_val_test-opts"></a>opts |  Additional arguments to spirv-val.   | List of strings | optional |  `[]`  |
| <a id="spirv_val_test-target_env"></a>target_env |  Target environment, for example vulkan1.3.   | String | optional |  `""`  |


<a id="vulkan_toolchain"></a>

## vulkan_toolchain

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "vulkan_toolchain")

vulkan_toolchain(<a href="#vulkan_toolchain-name">name</a>, <a href="#vulkan_toolchain-dxc">dxc</a>, <a href="#vulkan_toolchain-env">env</a>, <a href="#vulkan_toolchain-glslc">glslc</a>, <a href="#vulkan_toolchain-slangc">slangc</a>, <a href="#vulkan_toolchain-spirv_cross">spirv_cross</a>, <a href="#vulkan_toolchain-spirv_opt">spirv_opt</a>, <a href="#vulkan_toolchain-spirv_val">spirv_val</a>)
</pre>



**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="vulkan_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="vulkan_toolchain-dxc"></a>dxc |  Path to dxc   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="vulkan_toolchain-env"></a>env |  Environment for compiler actions. `$(REPOSITORY)` expands to the toolchain repository's path relative to the execution root.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="vulkan_toolchain-glslc"></a>glslc |  Path to glslc   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="vulkan_toolchain-slangc"></a>slangc |  Path to slangc   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="vulkan_toolchain-spirv_cross"></a>spirv_cross |  Path to spirv_cross   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="vulkan_toolchain-spirv_opt"></a>spirv_opt |  Path to spirv_opt   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="vulkan_toolchain-spirv_val"></a>spirv_val |  Path to spirv_val   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |


<a id="ShaderGroupInfo"></a>

## ShaderGroupInfo

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "ShaderGroupInfo")

ShaderGroupInfo(<a href="#ShaderGroupInfo-list">list</a>)
</pre>

A collection of shader infos.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="ShaderGroupInfo-list"></a>list |  List of ShaderInfo structures    |


<a id="ShaderInfo"></a>

## ShaderInfo

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "ShaderInfo")

ShaderInfo(<a href="#ShaderInfo-binary">binary</a>, <a href="#ShaderInfo-assembly">assembly</a>, <a href="#ShaderInfo-reflection">reflection</a>, <a href="#ShaderInfo-hash">hash</a>, <a href="#ShaderInfo-depfile">depfile</a>, <a href="#ShaderInfo-entry">entry</a>, <a href="#ShaderInfo-stage">stage</a>, <a href="#ShaderInfo-defines">defines</a>, <a href="#ShaderInfo-target">target</a>)
</pre>

Shader metadata returned by the shader targets during compilation.

This is useful for building all kind of shader databases.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="ShaderInfo-binary"></a>binary |  Binary output file containing the compiled shader bytecode    |
| <a id="ShaderInfo-assembly"></a>assembly |  Assembly output file (if generated, HLSL-specific)    |
| <a id="ShaderInfo-reflection"></a>reflection |  Reflection output file (if generated)    |
| <a id="ShaderInfo-hash"></a>hash |  Hash output file (if generated, HLSL-specific)    |
| <a id="ShaderInfo-depfile"></a>depfile |  Dependency output file (if generated, Slang-specific)    |
| <a id="ShaderInfo-entry"></a>entry |  Shader entry point function name    |
| <a id="ShaderInfo-stage"></a>stage |  Shader stage    |
| <a id="ShaderInfo-defines"></a>defines |  List of shader defines used during compilation    |
| <a id="ShaderInfo-target"></a>target |  Compilation target (note: this depends on compiler used)    |


<a id="download_sdk"></a>

## download_sdk

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "download_sdk")

download_sdk(<a href="#download_sdk-name">name</a>, <a href="#download_sdk-build_file">build_file</a>, <a href="#download_sdk-darwin_amd64">darwin_amd64</a>, <a href="#download_sdk-darwin_arm64">darwin_arm64</a>, <a href="#download_sdk-linux_amd64">linux_amd64</a>, <a href="#download_sdk-macos_components">macos_components</a>, <a href="#download_sdk-version">version</a>,
             <a href="#download_sdk-windows_amd64">windows_amd64</a>, <a href="#download_sdk-windows_arm64">windows_arm64</a>, <a href="#download_sdk-windows_components">windows_components</a>, <a href="#download_sdk-windows_skip_runtime">windows_skip_runtime</a>)
</pre>

Downloads and installs the Vulkan SDK for the current platform (Windows, Linux, macOS).

To use a mirror, provide one dictionary per host OS and architecture. Keep the original
runtime ZIP filename on Windows. If any mirror is configured, the current host must have
an entry. Omit all mirror entries to use the bundled `versions.json`.

```bazel
vulkan_sdk.toolchain(
    version = "1.4.313",
    linux_amd64 = {
        "url": "https://mirror.example/vulkansdk-linux-x86_64-1.4.313.0.tar.xz",
        "sha": "4e957b66ade85eeaee95932aa7e3b45aea64db373c58a5eaefc8228cc71445c2",
    },
)
```

These rely on command line installation described in "Getting started" docs on LunarG.
- https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="download_sdk-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="download_sdk-build_file"></a>build_file |  -   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_vulkan//vulkan/private:template.BUILD"`  |
| <a id="download_sdk-darwin_amd64"></a>darwin_amd64 |  Custom SDK download for `darwin_amd64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="download_sdk-darwin_arm64"></a>darwin_arm64 |  Custom SDK download for `darwin_arm64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="download_sdk-linux_amd64"></a>linux_amd64 |  Custom SDK download for `linux_amd64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="download_sdk-macos_components"></a>macos_components |  Optional Vulkan SDK components to install on macOS.<br><br>These are passed to the installer after `--confirm-command install`.<br><br>Known components: `com.lunarg.vulkan.usr`, `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`, `com.lunarg.vulkan.volk`, `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.ios`, `com.lunarg.vulkan.kosmic`.   | List of strings | optional |  `[]`  |
| <a id="download_sdk-version"></a>version |  Vulkan SDK version to download and install.<br><br>This expects a version in the format of `1.4.313.0` or `1.4.313`. When 3 components are provided, `.0` will be appended automatically to make it 4 components.   | String | required |  |
| <a id="download_sdk-windows_amd64"></a>windows_amd64 |  Custom SDK download for `windows_amd64` with `url` and `sha` (SHA-256). Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="download_sdk-windows_arm64"></a>windows_arm64 |  Custom SDK download for `windows_arm64` with `url` and `sha` (SHA-256). Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="download_sdk-windows_components"></a>windows_components |  Optional Vulkan SDK components to install on Windows.<br><br>These are passed to the installer between `--confirm-command install` and `copy_only=1`.<br><br>Known components: `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`, `com.lunarg.vulkan.volk`, `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.debug`.   | List of strings | optional |  `[]`  |
| <a id="download_sdk-windows_skip_runtime"></a>windows_skip_runtime |  Skip downloading the Vulkan runtime on Windows. C++ targets still link against the SDK's `vulkan-1.lib`, but the system must provide `vulkan-1.dll` when running the application.   | Boolean | optional |  `False`  |


<a id="install_sdk"></a>

## install_sdk

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "install_sdk")

install_sdk(<a href="#install_sdk-name">name</a>, <a href="#install_sdk-build_file">build_file</a>, <a href="#install_sdk-darwin_amd64">darwin_amd64</a>, <a href="#install_sdk-darwin_arm64">darwin_arm64</a>, <a href="#install_sdk-linux_amd64">linux_amd64</a>, <a href="#install_sdk-macos_components">macos_components</a>, <a href="#install_sdk-version">version</a>,
            <a href="#install_sdk-windows_amd64">windows_amd64</a>, <a href="#install_sdk-windows_arm64">windows_arm64</a>, <a href="#install_sdk-windows_components">windows_components</a>, <a href="#install_sdk-windows_skip_runtime">windows_skip_runtime</a>)
</pre>

Downloads and installs the Vulkan SDK for the current platform (Windows, Linux, macOS).

To use a mirror, provide one dictionary per host OS and architecture. Keep the original
runtime ZIP filename on Windows. If any mirror is configured, the current host must have
an entry. Omit all mirror entries to use the bundled `versions.json`.

```bazel
vulkan_sdk.toolchain(
    version = "1.4.313",
    linux_amd64 = {
        "url": "https://mirror.example/vulkansdk-linux-x86_64-1.4.313.0.tar.xz",
        "sha": "4e957b66ade85eeaee95932aa7e3b45aea64db373c58a5eaefc8228cc71445c2",
    },
)
```

These rely on command line installation described in "Getting started" docs on LunarG.
- https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="install_sdk-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="install_sdk-build_file"></a>build_file |  -   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_vulkan//vulkan/private:template.BUILD"`  |
| <a id="install_sdk-darwin_amd64"></a>darwin_amd64 |  Custom SDK download for `darwin_amd64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="install_sdk-darwin_arm64"></a>darwin_arm64 |  Custom SDK download for `darwin_arm64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="install_sdk-linux_amd64"></a>linux_amd64 |  Custom SDK download for `linux_amd64` with `url` and `sha` (SHA-256).   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="install_sdk-macos_components"></a>macos_components |  Optional Vulkan SDK components to install on macOS.<br><br>These are passed to the installer after `--confirm-command install`.<br><br>Known components: `com.lunarg.vulkan.usr`, `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`, `com.lunarg.vulkan.volk`, `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.ios`, `com.lunarg.vulkan.kosmic`.   | List of strings | optional |  `[]`  |
| <a id="install_sdk-version"></a>version |  Vulkan SDK version to download and install.<br><br>This expects a version in the format of `1.4.313.0` or `1.4.313`. When 3 components are provided, `.0` will be appended automatically to make it 4 components.   | String | required |  |
| <a id="install_sdk-windows_amd64"></a>windows_amd64 |  Custom SDK download for `windows_amd64` with `url` and `sha` (SHA-256). Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="install_sdk-windows_arm64"></a>windows_arm64 |  Custom SDK download for `windows_arm64` with `url` and `sha` (SHA-256). Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: String -> String</a> | optional |  `{}`  |
| <a id="install_sdk-windows_components"></a>windows_components |  Optional Vulkan SDK components to install on Windows.<br><br>These are passed to the installer between `--confirm-command install` and `copy_only=1`.<br><br>Known components: `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`, `com.lunarg.vulkan.volk`, `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.debug`.   | List of strings | optional |  `[]`  |
| <a id="install_sdk-windows_skip_runtime"></a>windows_skip_runtime |  Skip downloading the Vulkan runtime on Windows. C++ targets still link against the SDK's `vulkan-1.lib`, but the system must provide `vulkan-1.dll` when running the application.   | Boolean | optional |  `False`  |


<a id="local_sdk"></a>

## local_sdk

<pre>
load("@rules_vulkan//vulkan:defs.bzl", "local_sdk")

local_sdk(<a href="#local_sdk-name">name</a>, <a href="#local_sdk-build_file">build_file</a>, <a href="#local_sdk-path">path</a>, <a href="#local_sdk-version">version</a>)
</pre>

Imports an installed Vulkan SDK from an absolute path or the VULKAN_SDK
environment variable. The SDK must contain the Vulkan headers, loader
library, glslc, dxc, slangc and spirv-cross. Windows uses the system runtime.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="local_sdk-name"></a>name |  A unique name for this repository.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="local_sdk-build_file"></a>build_file |  -   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `"@rules_vulkan//vulkan/private:template.BUILD"`  |
| <a id="local_sdk-path"></a>path |  Absolute SDK root. Defaults to the VULKAN_SDK environment variable.   | String | optional |  `""`  |
| <a id="local_sdk-version"></a>version |  Check X.Y.Z against Vulkan headers. X.Y.Z.W also requires matching LunarG installer metadata.   | String | optional |  `""`  |

**ENVIRONMENT VARIABLES**

This repository rule depends on the following environment variables:

* `VULKAN_SDK`


