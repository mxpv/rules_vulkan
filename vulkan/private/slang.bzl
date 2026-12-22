"""
A rule to compile Slang shaders.
"""

load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("//vulkan:providers.bzl", "ShaderInfo")
load("//vulkan/private:common.bzl", "resolve_includes")
load("//vulkan/private:stage.bzl", "normalize_stage")

def _targets_spirv(target, opts):
    """Returns whether the `target` attribute or slangc options select SPIR-V."""
    args = ["-target", target] + opts
    return ("-target", "spirv") in zip(args, args[1:])

def slang_extension(target, profile, opts):
    """Returns the default extension of the compiled output.

    Args:
        target: The `target` attribute.
        profile: The `profile` attribute.
        opts: Additional slangc options.

    Returns:
        The file extension, including the leading dot.
    """

    # slangc writes compiled code instead of an IR module when a target is set or inferred from the profile.
    compiled = target or profile or "-target" in opts or "-profile" in opts
    if "-emit-ir" in opts and not compiled:
        return ".slang-module"

    return ".spv" if _targets_spirv(target, opts) else ".out"

def slang_entry(entry, target, opts):
    """Returns the name of `entry` in the output for the `target` attribute and slangc options."""

    # Slang normally renames a single SPIR-V entry point to "main".
    if entry and _targets_spirv(target, opts) and "-fvk-use-entrypoint-name" not in opts:
        return "main"
    return entry

def _slang_shader_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info

    extra_opts = ctx.attr._extra_opts[BuildSettingInfo].value
    ext = slang_extension(ctx.attr.target, ctx.attr.profile, ctx.attr.opts + extra_opts)
    compiled_file = ctx.actions.declare_file(ctx.attr.out or ctx.label.name + ext)
    all_files = [compiled_file]

    args = ctx.actions.args()

    # slangc uses the first definition of a macro and the first matching include directory, so the target's own come
    # first.
    args.add_all(ctx.attr.defines, before_each = "-D")
    args.add_all(resolve_includes(ctx), before_each = "-I")

    # For most other options the last one wins, so global options come before those of the target.
    args.add_all(extra_opts)

    if ctx.attr.profile:
        args.add("-profile", ctx.attr.profile)
    if ctx.attr.target:
        args.add("-target", ctx.attr.target)

    args.add("-o", compiled_file)

    if ctx.attr.stage:
        args.add("-stage", ctx.attr.stage)

    if ctx.attr.entry:
        args.add("-entry", ctx.attr.entry)

    if ctx.attr.lang:
        args.add("-lang", ctx.attr.lang)

    # Emit reflection data to a file
    reflection_file = None
    if ctx.attr.reflect:
        reflection_file = ctx.actions.declare_file(ctx.attr.reflect)
        args.add("-reflection-json", reflection_file.path)
        all_files.append(reflection_file)

    depfile_file = None
    if ctx.attr.depfile:
        depfile_file = ctx.actions.declare_file(ctx.attr.depfile)
        args.add("-depfile", depfile_file.path)
        all_files.append(depfile_file)

    # Append user-defined extra arguments
    args.add_all(ctx.attr.opts)

    # Input shader source file
    args.add_all(ctx.files.srcs)

    ctx.actions.run(
        inputs = ctx.files.srcs + ctx.files.hdrs,
        outputs = all_files,
        arguments = [args],
        executable = sdk.slangc,
        tools = sdk.tools["slangc"],
        env = sdk.env,
        progress_message = "Compiling Slang shader %s" % ", ".join([f.short_path for f in ctx.files.srcs]),
        mnemonic = "SlangCompile",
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
            entry = slang_entry(ctx.attr.entry, ctx.attr.target, ctx.attr.opts + extra_opts),
            assembly = None,
            reflection = reflection_file,
            hash = None,
            depfile = depfile_file,
            stage = normalize_stage(ctx.attr.stage),
            defines = ctx.attr.defines,
            target = ctx.attr.target if ctx.attr.target else None,
        ),
    ]

slang_shader = rule(
    implementation = _slang_shader_impl,
    doc = """
    Rule to compile Slang shaders.

    The default output is the compiled shader only. The `all_files` output group also contains the files requested
    with `reflect` and `depfile`, e.g. `bazel build //:shader --output_groups=all_files`.
    """,
    attrs = {
        "srcs": attr.label_list(
            allow_files = True,
            mandatory = True,
            doc = "Slang input shader files",
        ),
        "out": attr.string(
            doc = """Specify a path where generated output should be written (-o <path>).
            Defaults to `<name>.spv` for the `spirv` target, `<name>.slang-module` for a Slang IR module (`-emit-ir`
            without a target or profile), or `<name>.out` otherwise.""",
        ),
        "reflect": attr.string(
            doc = "Emit reflection data in JSON format to a file",
        ),
        "depfile": attr.string(
            doc = "Save the source file dependency list in a file (-depfile <name>.dep)",
        ),
        "entry": attr.string(
            doc = "Entry point name",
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

            List every file the shader includes or imports, directly or indirectly. On Windows, a build can succeed with
            a file missing from this list, but the shader won't be rebuilt when that file changes.
            """,
        ),
        "defines": attr.string_list(
            doc = "Insert a preprocessor macro",
        ),
        "stage": attr.string(
            doc = "Stage of an entry point function (vertex, pixel, compute, etc)",
        ),
        "profile": attr.string(
            doc = "Shader profile for code generation (sm_6_6, vs_6_6, glsl_460, etc)",
        ),
        "target": attr.string(
            doc = """Format in which code should be generated (hlsl, dxil, dxil-asm, glsl, spirv, metal, metallib, etc).
            Omit both this field and `profile` when compiling to a Slang IR module with `-emit-ir`, otherwise slangc
            writes compiled code instead of a module. When omitted, the `target` field in `ShaderInfo` will be
            `None`.""",
        ),
        "lang": attr.string(
            doc = "Set source language for the shader (slang, hlsl, glsl, cpp, etc)",
        ),
        "opts": attr.string_list(
            doc = """Additional arguments to pass to the compiler.

            These options and the target's attributes take precedence over the global `//vulkan/settings:slangc_opts`
            build setting, unless the compiler rejects or combines the conflicting options.

            Set macros and the output format with `defines` and `target`. slangc uses the first `-D` for a macro, and
            generates code for every `-target`.
            """,
        ),
        "_extra_opts": attr.label(
            default = "//vulkan/settings:slangc_opts",
            doc = "Add extra options provided via Bazel's build settings.",
        ),
    },
    toolchains = ["//vulkan:toolchain_type"],
    provides = [ShaderInfo],
)
