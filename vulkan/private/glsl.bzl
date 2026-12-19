"""
A rule to compile GLSL shaders.
"""

load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("//vulkan:providers.bzl", "ShaderInfo")
load("//vulkan/private:common.bzl", "resolve_includes")

_STAGES = (
    "vert",
    "tesc",
    "tese",
    "geom",
    "frag",
    "comp",
    "task",
    "mesh",
    "rgen",
    "rint",
    "rahit",
    "rchit",
    "rmiss",
    "rcall",
)

def infer_glsl_stage(filename):
    """Returns the GLSL stage suffix, or None if the filename is ambiguous."""
    _, dot, stage = filename.removesuffix(".glsl").rpartition(".")
    return stage if dot and stage in _STAGES else None

def _glsl_shader_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info
    src = ctx.file.src
    stage = ctx.attr.stage or infer_glsl_stage(src.basename)
    if not stage:
        fail("Cannot infer the shader stage from '{}'. Set 'stage' explicitly.".format(src.basename))

    compiled_file = ctx.actions.declare_file(ctx.attr.out or ctx.label.name + ".out")
    all_files = [compiled_file]

    args = ctx.actions.args()

    args.add_all([
        "-o",
        compiled_file,
        "-fshader-stage={}".format(stage),
    ])

    args.add_all(ctx.attr.defines, format_each = "-D%s")
    args.add_all(resolve_includes(ctx), before_each = "-I")

    if ctx.attr.std:
        args.add(ctx.attr.std, format = "-std=%s")

    if ctx.attr.target_env:
        args.add(ctx.attr.target_env, format = "--target-env=%s")

    if ctx.attr.target_spv:
        args.add(ctx.attr.target_spv, format = "--target-spv=%s")

    # Append user-defined extra arguments
    args.add_all(ctx.attr.opts)

    # Append build settings options.
    extra_opts = ctx.attr._extra_opts[BuildSettingInfo].value
    args.add_all(extra_opts)

    # Specify shader inputs.
    args.add(src.path)

    ctx.actions.run(
        inputs = [src] + ctx.files.hdrs,
        outputs = all_files,
        arguments = [args],
        executable = sdk.glslc,
        tools = sdk.tools["glslc"],
        env = sdk.env,
        progress_message = "Compiling GLSL shader %s" % src.path,
        mnemonic = "GlslCompile",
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
            entry = "main",
            assembly = None,
            reflection = None,
            hash = None,
            depfile = None,
            stage = stage,
            defines = ctx.attr.defines,
            target = ctx.attr.target_spv,
        ),
    ]

glsl_shader = rule(
    implementation = _glsl_shader_impl,
    doc = """
    Compiles a GLSL shader with `glslc`.

    **Compiling shader variants**

    Use a list comprehension in your `BUILD` file to compile the same shader with different sets of defines.

    ```starlark
    load("@rules_vulkan//vulkan:defs.bzl", "glsl_shader")

    [
        glsl_shader(
            name = "material_" + variant,
            src = "material.frag",
            defines = defines,
        )
        for variant, defines in {
            "basic": [],
            "normal": ["USE_NORMAL_MAP"],
            "full": ["USE_NORMAL_MAP", "USE_SHADOWS"],
        }.items()
    ]
    ```

    You can build `:material_basic`, `:material_normal`, and `:material_full` independently.
    """,
    attrs = {
        "src": attr.label(
            allow_single_file = True,
            mandatory = True,
            doc = "Input GLSL shader source to compile",
        ),
        "out": attr.string(
            doc = "Output filename. Defaults to `<name>.out`.",
        ),
        "stage": attr.string(
            doc = """Shader stage (e.g. `vertex` or `vert`). An explicit value overrides the filename.

            Inferred from the source extension when omitted, including before a trailing `.glsl`
            (e.g. `lighting.frag.glsl`). Supported extensions are {}.
            Set this explicitly for other filenames.""".format(", ".join(["`.{}`".format(s) for s in _STAGES])),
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
            """,
        ),
        "defines": attr.string_list(
            doc = "List of macro defines",
        ),
        "std": attr.string(
            doc = """
            Version and profile for GLSL input files.

            Possible values are concatenations of version and profile, e.g. `310es`, `450core`, etc.
            """,
        ),
        "target_env": attr.string(
            doc = """
            Set the target client environment, and the semantics of warnings and errors.

            An optional suffix can specify the client version.
            """,
        ),
        "target_spv": attr.string(
            doc = """
            Set the SPIR-V version to be used for the generated SPIR-V module.

            The default is the highest version of SPIR-V required to be supported for the target environment.
            For example, default for `vulkan1.0` is `spv1.0`.
            """,
        ),
        "opts": attr.string_list(
            doc = """Additional arguments to pass to the compiler.

            Flags from `//vulkan/settings:glslc_opts` are appended after these, so the global build setting takes
            precedence on conflicting flags.
            """,
        ),
        "_extra_opts": attr.label(
            default = "//vulkan/settings:glslc_opts",
            doc = "Add extra options provided via Bazel's build settings.",
        ),
    },
    toolchains = ["//vulkan:toolchain_type"],
    provides = [ShaderInfo],
)
