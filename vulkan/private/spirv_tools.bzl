"""SPIR-V post-processing and validation."""

load("@aspect_bazel_lib//lib:paths.bzl", "BASH_RLOCATION_FUNCTION", "to_rlocation_path")
load("@bazel_skylib//lib:shell.bzl", "shell")
load("//vulkan:providers.bzl", "ShaderGroupInfo", "ShaderInfo")

def _spirv_opt_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info
    if not sdk.spirv_opt:
        fail("spirv_opt requires spirv-opt in the Vulkan SDK toolchain")

    src = ctx.attr.src
    info = src[ShaderInfo] if ShaderInfo in src else None
    binary = info.binary if info else ctx.file.src
    output = ctx.actions.declare_file(ctx.attr.out or ctx.label.name + ".spv")
    args = ctx.actions.args()
    if ctx.attr.target_env:
        args.add(ctx.attr.target_env, format = "--target-env=%s")
    args.add_all(ctx.attr.opts)
    args.add(binary)
    args.add("-o", output)
    ctx.actions.run(
        executable = sdk.spirv_opt,
        tools = sdk.tools["spirv_opt"],
        env = sdk.env,
        arguments = [args],
        inputs = [binary],
        outputs = [output],
        mnemonic = "SpirvOpt",
        progress_message = "Optimizing SPIR-V %{input}",
    )

    # Assembly, hashes and reflection describe the original binary.
    return [
        DefaultInfo(files = depset([output])),
        OutputGroupInfo(all_files = depset([output])),
        ShaderInfo(
            binary = output,
            entry = getattr(info, "entry", None),
            stage = getattr(info, "stage", None),
            defines = getattr(info, "defines", []),
            target = getattr(info, "target", None),
            assembly = None,
            reflection = None,
            hash = None,
            depfile = None,
        ),
    ]

spirv_opt = rule(
    implementation = _spirv_opt_impl,
    doc = """Run spirv-opt on a shader or standalone SPIR-V module.

    Pass optimization flags in `opts`, for example `["-O", "--strip-debug"]`.
    The output retains the shader's entry point, stage, defines and target.
    """,
    attrs = {
        "src": attr.label(mandatory = True, allow_single_file = True, doc = "Input SPIR-V binary or shader target."),
        "opts": attr.string_list(doc = "Passes and flags for spirv-opt, in order."),
        "target_env": attr.string(doc = "Target environment, for example vulkan1.3."),
        "out": attr.string(doc = "Output filename. Defaults to <name>.spv."),
    },
    provides = [ShaderInfo],
    toolchains = ["//vulkan:toolchain_type"],
)

def spirv_modules(srcs):
    """Collect the distinct files that `spirv_val_test` validates.

    Args:
        srcs: Targets from the `srcs` attribute.

    Returns:
        List of files.
    """
    binaries = []
    for src in srcs:
        if ShaderGroupInfo in src:
            binaries.extend([info.binary for info in src[ShaderGroupInfo].list])

            # Files added to a group directly have no ShaderInfo. The group also holds headers, assembly and other
            # secondary outputs, so only the extension identifies SPIR-V.
            binaries.extend([f for f in src[DefaultInfo].files.to_list() if f.extension == "spv"])
        elif ShaderInfo in src:
            binaries.append(src[ShaderInfo].binary)
        else:
            binaries.extend(src[DefaultInfo].files.to_list())

    return depset(binaries).to_list()

def _spirv_val_test_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info
    if not sdk.spirv_val:
        fail("spirv_val_test requires spirv-val in the Vulkan SDK toolchain")

    binaries = spirv_modules(ctx.attr.srcs)
    if not binaries:
        fail("spirv_val_test requires at least one SPIR-V module")

    args = (["--target-env", ctx.attr.target_env] if ctx.attr.target_env else []) + ctx.attr.opts
    windows = ctx.target_platform_has_constraint(ctx.attr._windows[platform_common.ConstraintValueInfo])
    test = ctx.actions.declare_file(ctx.label.name + (".bat" if windows else ".sh"))
    if windows:
        # Stable keys keep spaces and shell metacharacters out of batch commands.
        aliases = {"spirv_val/validator.exe": sdk.spirv_val}
        aliases.update({"spirv_val/{}.spv".format(i): f for i, f in enumerate(binaries)})
        files = ctx.runfiles(root_symlinks = aliases)
        script = _windows_test(binaries, args)
    else:
        script = _bash_test(ctx, sdk.spirv_val, binaries, args)
        files = ctx.runfiles(files = [sdk.spirv_val] + binaries)
        files = files.merge(ctx.attr._bash_runfiles[DefaultInfo].default_runfiles)
    ctx.actions.write(test, script, is_executable = True)
    return [DefaultInfo(executable = test, runfiles = files.merge(sdk.validator_runfiles))]

def _bash_test(ctx, validator, binaries, args):
    lines = [
        "#!/usr/bin/env bash",
        BASH_RLOCATION_FUNCTION,
        "validator=$(rlocation {})".format(shell.quote(to_rlocation_path(ctx, validator))),
        "set -- " + " ".join([shell.quote(arg) for arg in args]),
        "status=0",
    ]
    for binary in binaries:
        lines.extend([
            "module=$(rlocation {})".format(shell.quote(to_rlocation_path(ctx, binary))),
            'echo "Validating $module"',
            '"$validator" "$@" "$module" || status=1',
        ])
    return "\n".join(lines + ["exit $status", ""])

def _batch_quote(arg):
    if '"' in arg or "\n" in arg or "\r" in arg:
        fail("Invalid argument for the Windows SPIR-V validator: {}".format(arg))
    return '"' + arg.replace("%", "%%") + '"'

def _windows_test(binaries, args):
    # Resolve all aliases in one pass when Windows uses a runfiles manifest.
    lines = [
        "@echo off",
        "setlocal DisableDelayedExpansion",
        "set status=0",
        "if defined RUNFILES_MANIFEST_FILE (",
        '  for /f "usebackq tokens=1,*" %%a in ("%RUNFILES_MANIFEST_FILE%") do set "rf/%%a=%%b"',
        ") else (",
        '  set "rf/spirv_val/validator.exe=%TEST_SRCDIR%/spirv_val/validator.exe"',
        '  for /l %%i in (0,1,{}) do set "rf/spirv_val/%%i.spv=%TEST_SRCDIR%/spirv_val/%%i.spv"'.format(len(binaries) - 1),
        ")",
    ]
    opts = " ".join([_batch_quote(arg) for arg in args])
    for i, binary in enumerate(binaries):
        lines.extend([
            "echo Validating " + _batch_quote(binary.short_path),
            '"%rf/spirv_val/validator.exe%" {} "%rf/spirv_val/{}.spv%" || set status=1'.format(opts, i),
        ])
    return "\r\n".join(lines + ["exit /b %status%", ""])

spirv_val_test = rule(
    implementation = _spirv_val_test_impl,
    test = True,
    doc = """Validate each distinct SPIR-V module with spirv-val at test time.

    Shader groups contribute the binaries of their shaders and every `.spv` file.
    Other files in a group, such as headers and reflection data, are skipped. List
    a SPIR-V file with another extension directly in `srcs` to validate it.

    The test reports every invalid module and fails if any validation fails.
    """,
    attrs = {
        "srcs": attr.label_list(
            doc = "SPIR-V files, shader targets or groups whose shaders all compile to SPIR-V.",
            allow_files = True,
            mandatory = True,
            allow_empty = False,
        ),
        "target_env": attr.string(doc = "Target environment, for example vulkan1.3."),
        "opts": attr.string_list(doc = "Additional arguments to spirv-val."),
        "_windows": attr.label(default = "@platforms//os:windows"),
        "_bash_runfiles": attr.label(default = "@bazel_tools//tools/bash/runfiles"),
    },
    toolchains = ["//vulkan:toolchain_type"],
)
