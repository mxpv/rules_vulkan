"""
A rule to compile GLSL shaders.
"""

load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("//vulkan:providers.bzl", "ShaderInfo")
load("//vulkan/private:common.bzl", "resolve_includes")
load("//vulkan/private:stage.bzl", "normalize_stage")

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

# glslc options that write text instead of a SPIR-V binary.
_TEXT_OPTS = ("-E", "-M", "-MM", "-S", "-mfmt=c", "-mfmt=num")

def glsl_extension(opts):
    """Returns the default output extension for the given glslc options."""
    return ".out" if any([opt in _TEXT_OPTS for opt in opts]) else ".spv"

def _glsl_shader_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info
    src = ctx.file.src
    stage = ctx.attr.stage or infer_glsl_stage(src.basename)
    if not stage:
        fail("Cannot infer the shader stage from '{}'. Set 'stage' explicitly.".format(src.basename))

    extra_opts = ctx.attr._extra_opts[BuildSettingInfo].value
    ext = glsl_extension(ctx.attr.opts + extra_opts)
    compiled_file = ctx.actions.declare_file(ctx.attr.out or ctx.label.name + ext)
    all_files = [compiled_file]

    args = ctx.actions.args()

    # Compilers search include directories in order, so the target's own come first.
    args.add_all(resolve_includes(ctx), before_each = "-I")

    # For most other options the last one wins, so global options come before those of the target.
    args.add_all(extra_opts)

    args.add_all([
        "-o",
        compiled_file,
        "-fshader-stage={}".format(stage),
    ])

    args.add_all(ctx.attr.defines, format_each = "-D%s")

    if ctx.attr.std:
        args.add(ctx.attr.std, format = "-std=%s")

    if ctx.attr.target_env:
        args.add(ctx.attr.target_env, format = "--target-env=%s")

    if ctx.attr.target_spv:
        args.add(ctx.attr.target_spv, format = "--target-spv=%s")

    # Append user-defined extra arguments
    args.add_all(ctx.attr.opts)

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
            stage = normalize_stage(stage),
            defines = ctx.attr.defines,
            target = ctx.attr.target_spv,
        ),
    ]

glsl_shader = rule(
    implementation = _glsl_shader_impl,
    doc = """
    Rule to compile GLSL shader.
    """,
    attrs = {
        "src": attr.label(
            allow_single_file = True,
            mandatory = True,
            doc = "Input GLSL shader source to compile",
        ),
        "out": attr.string(
            doc = """Output filename. Defaults to `<name>.spv`, or `<name>.out` when `opts` or the global
            `//vulkan/settings:glslc_opts` build setting select a text format (e.g. `-S`).""",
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

            List every file the shader includes, directly or indirectly. On Windows, a build can succeed with a
            file missing from this list, but the shader won't be rebuilt when that file changes.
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

            These options and the target's attributes take precedence over the global `//vulkan/settings:glslc_opts`
            build setting, unless the compiler rejects or combines the conflicting options.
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
