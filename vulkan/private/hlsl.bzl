"""
A rule to compile HLSL shaders using DirectXShaderCompiler (dxc).
"""

load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("//vulkan:providers.bzl", "ShaderInfo")
load("//vulkan/private:common.bzl", "resolve_includes")

# Short GLSL stage names for HLSL target profiles. Library targets have none, as they can contain several stages.
# See https://github.com/KhronosGroup/SPIRV-Cross/blob/d8e3e2b141b8c8a167b2e3984736a6baacff316c/main.cpp#L1151
_STAGES = {
    "vs": "vert",
    "ps": "frag",
    "cs": "comp",
    "gs": "geom",
    "hs": "tesc",
    "ds": "tese",
    "ms": "mesh",
    "as": "task",
}

def _hlsl_shader_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info

    extra_opts = ctx.attr._extra_opts[BuildSettingInfo].value

    # The backend determines the default extension.
    spirv = "-spirv" in ctx.attr.opts or "-spirv" in extra_opts
    ext = ".spv" if spirv else ".cso"
    compiled_file = ctx.actions.declare_file(ctx.attr.out or ctx.label.name + ext)
    all_files = [compiled_file]

    args = ctx.actions.args()

    # Target + shader output path (required).
    args.add_all(["-T", ctx.attr.target, "-Fo", compiled_file])

    # Entry point
    if ctx.attr.entry:
        args.add("-E", ctx.attr.entry)

    # Append macro defines
    args.add_all(ctx.attr.defines, before_each = "-D")
    args.add_all(resolve_includes(ctx), before_each = "-I")

    # Specify root signature from #define
    if ctx.attr.def_root_sig:
        args.add("-rootsig-define", ctx.attr.def_root_sig)

    # Output assembly code
    asm_file = None
    if ctx.attr.asm:
        asm_file = ctx.actions.declare_file(ctx.attr.asm)
        args.add("-Fc", asm_file)
        all_files.append(asm_file)

    # Output reflection
    reflection_file = None
    if ctx.attr.reflect:
        reflection_file = ctx.actions.declare_file(ctx.attr.reflect)
        args.add("-Fre", reflection_file)
        all_files.append(reflection_file)

    # Output hash.
    hash_file = None
    if ctx.attr.hash:
        hash_file = ctx.actions.declare_file(ctx.attr.hash)
        args.add("-Fsh", hash_file)
        all_files.append(hash_file)

    # Append user-defined extra arguments
    args.add_all(ctx.attr.opts)

    # Append build settings options.
    args.add_all(extra_opts)

    # Specify input shader source file
    src = ctx.file.src
    args.add(src.path)

    ctx.actions.run(
        inputs = [src] + ctx.files.hdrs,
        outputs = all_files,
        arguments = [args],
        executable = sdk.dxc,
        tools = sdk.tools["dxc"],
        env = sdk.env,
        progress_message = "Compiling HLSL shader %s" % src.path,
        mnemonic = "HlslCompile",
    )

    return [
        DefaultInfo(
            files = depset([compiled_file]),
        ),
        OutputGroupInfo(
            all_files = depset(all_files),
        ),
        ShaderInfo(
            binary = compiled_file,
            entry = ctx.attr.entry,
            assembly = asm_file,
            reflection = reflection_file,
            hash = hash_file,
            depfile = None,
            stage = _STAGES.get(ctx.attr.target[:2]),
            defines = ctx.attr.defines,
            target = ctx.attr.target,
        ),
    ]

hlsl_shader = rule(
    implementation = _hlsl_shader_impl,
    doc = """
    Rule to compile HLSL shaders using DirectXShaderCompiler.

    The target outputs `<name>.cso` by default, or `<name>.spv` when `-spirv` is passed via `opts` or the global
    `//vulkan/settings:dxc_opts` build setting. Pass other DXC flags the same way — e.g. `-HV 2021` for HLSL version,
    `-enable-16bit-types`, etc.

    The default output is the compiled shader only. The `all_files` output group also contains the files requested
    with `asm`, `reflect`, and `hash`, e.g. `bazel build //:shader --output_groups=all_files`.
    """,
    attrs = {
        "src": attr.label(
            allow_single_file = True,
            mandatory = True,
            doc = "Input HLSL shader source file",
        ),
        "out": attr.string(
            doc = "Compiled shader filename. Defaults to `<name>.cso` for DXIL or `<name>.spv` for SPIR-V.",
        ),
        "entry": attr.string(
            default = "main",
            doc = "Entry point name",
        ),
        "target": attr.string(
            mandatory = True,
            doc = "Target profile (e.g., cs_6_0, ps_6_0, etc.)",
        ),
        "defines": attr.string_list(
            doc = "List of macro defines",
        ),
        "includes": attr.string_list(
            doc = """List of include search directories, resolved relative to the package.

            Each entry produces two `-I` flags:

            - Source tree path (e.g. `foo/bar/common`) — for headers checked into the repository, when the include
              path you need differs from the directory that `hdrs` would auto-derive. For example, with a header at
              `pkg/common/nested/helper.h` and `#include "nested/helper.h"`, `hdrs` auto-derives
              `-I pkg/common/nested` but you actually need `-I pkg/common`. Adding `includes = ["common"]` provides
              that.
            - Bin directory path (e.g. `bazel-out/.../bin/foo/bar/common`) — same as above, but for headers generated
              by other rules (e.g. `genrule`), which are placed under the output directory rather than the source
              tree.

            Paths are constructed by joining the package path with the entry value (e.g. an entry `"common"` in
            package `foo/bar` resolves to `foo/bar/common`).

            Use this when the auto-derived paths from `hdrs` are not sufficient — for example, when the `#include`
            directive uses a path prefix that differs from the header file's immediate directory
            (e.g. `#include "subdir/header.h"` where the header is at `pkg/subdir/header.h` and `-I pkg` is needed).
            """,
        ),
        "hdrs": attr.label_list(
            allow_files = True,
            doc = """List of header file dependencies for shader compilation.

            Each unique directory containing a header file automatically generates a `-I` flag, so the compiler can
            find headers included by filename (e.g. `#include "common.h"`). These files are also added as action
            inputs so that Bazel tracks them as dependencies and triggers rebuilds when they change.

            List every file the shader includes, directly or indirectly. On Windows, a build can succeed with a
            file missing from this list, but the shader won't be rebuilt when that file changes.
            """,
        ),
        "def_root_sig": attr.string(
            doc = "Read root signature from a #define (-rootsig-define <value>)",
        ),
        "opts": attr.string_list(
            doc = """Additional arguments to pass to the DXC compiler.

            Pass `-spirv` here or globally via `//vulkan/settings:dxc_opts` to emit SPIR-V.
            The `out` filename does not change the output format.

            Flags from `//vulkan/settings:dxc_opts` are appended after these, so the global build setting takes
            precedence on conflicting flags.
            """,
        ),
        "asm": attr.string(
            doc = "Output assembly code listing file to the specified path (-Fc <file>)",
        ),
        "reflect": attr.string(
            doc = "Output reflection to the specified file (-Fre <file>)",
        ),
        "hash": attr.string(
            doc = "Output shader hash to the specified file (-Fsh <file>)",
        ),
        "_extra_opts": attr.label(
            default = "//vulkan/settings:dxc_opts",
            doc = "Add extra options provided via Bazel's build settings.",
        ),
    },
    toolchains = ["//vulkan:toolchain_type"],
    provides = [ShaderInfo],
)
