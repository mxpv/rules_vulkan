"""Analysis tests for SPIR-V validation inputs without an installed SDK."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@bazel_skylib//rules:write_file.bzl", "write_file")
load("//vulkan:defs.bzl", "ShaderInfo", "shader_group")
load("//vulkan/private:spirv_tools.bzl", "spirv_modules")

def _shader_impl(ctx):
    # Shader rules accept any output extension through `out`.
    binary = ctx.actions.declare_file(ctx.label.name + ".out")
    assembly = ctx.actions.declare_file(ctx.label.name + ".asm")
    ctx.actions.write(binary, "")
    ctx.actions.write(assembly, "")
    return [
        DefaultInfo(files = depset([binary])),
        OutputGroupInfo(all_files = depset([binary, assembly])),
        ShaderInfo(binary = binary, assembly = assembly),
    ]

_shader = rule(implementation = _shader_impl)

def _modules_impl(ctx):
    return [DefaultInfo(files = depset(spirv_modules(ctx.attr.srcs)))]

_modules = rule(
    implementation = _modules_impl,
    attrs = {"srcs": attr.label_list(allow_files = True)},
)

def _modules_test_impl(ctx):
    env = analysistest.begin(ctx)
    files = analysistest.target_under_test(env)[DefaultInfo].files.to_list()
    asserts.equals(env, sorted(ctx.attr.expected), sorted([f.basename for f in files]))
    return analysistest.end(env)

_modules_test = analysistest.make(
    _modules_test_impl,
    attrs = {"expected": attr.string_list()},
)

def spirv_tools_tests(name):
    """Check which files of a shader group are validated.

    Args:
        name: Test suite name.
    """
    _shader(name = "val_shader")
    for out in ["val_raw.spv", "val_raw.h"]:
        write_file(name = out + "_file", out = out)

    shader_group(
        name = "val_group",
        deps = [":val_raw.h", ":val_raw.spv", ":val_shader"],
    )
    shader_group(name = "val_nested", deps = [":val_group"])

    tests = []
    for case, (src, expected) in {
        # Files listed directly are validated whatever their extension is.
        "file": (":val_raw.h", ["val_raw.h"]),
        "group": (":val_group", ["val_raw.spv", "val_shader.out"]),
        "nested": (":val_nested", ["val_raw.spv", "val_shader.out"]),
    }.items():
        _modules(name = "val_" + case + "_modules", srcs = [src])
        _modules_test(
            name = "val_" + case + "_test",
            expected = expected,
            target_under_test = ":val_" + case + "_modules",
        )
        tests.append(":val_" + case + "_test")

    native.test_suite(name = name, tests = tests)
