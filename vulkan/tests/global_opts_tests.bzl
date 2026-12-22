"""Tests that shader targets can override the global compiler options."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@bazel_skylib//rules:write_file.bzl", "write_file")
load("//vulkan:defs.bzl", "glsl_shader", "hlsl_shader", "slang_shader")
load("//vulkan:toolchains.bzl", "vulkan_toolchain")

def _global_opts_test_impl(ctx):
    env = analysistest.begin(ctx)
    argv = analysistest.target_actions(env)[0].argv

    order = [arg for arg in argv if arg in ctx.attr.expected]
    asserts.equals(env, ctx.attr.expected, order)
    return analysistest.end(env)

_global_opts_test = analysistest.make(
    _global_opts_test_impl,
    attrs = {"expected": attr.string_list()},
    config_settings = {
        "//command_line_option:extra_toolchains": "//vulkan/tests:fake_toolchain",
        str(Label("//vulkan/settings:dxc_opts")): ["-global"],
        str(Label("//vulkan/settings:glslc_opts")): ["-global"],
        str(Label("//vulkan/settings:slangc_opts")): ["-global"],
    },
)

def global_opts_tests(name):
    """Creates tests for the order of global and target options.

    Args:
        name: Name of the test suite.
    """
    write_file(
        name = "fake_tool",
        out = "fake_tool.exe",
        is_executable = True,
    )
    vulkan_toolchain(
        name = "fake_sdk",
        dxc = ":fake_tool",
        glslc = ":fake_tool",
        slangc = ":fake_tool",
        spirv_cross = ":fake_tool",
    )
    native.toolchain(
        name = "fake_toolchain",
        toolchain = ":fake_sdk",
        toolchain_type = "//vulkan:toolchain_type",
    )

    # The sources do not exist, as the tests only look at the command lines.
    common = {
        "defines": ["X=1"],
        "includes": ["inc"],
        "opts": ["-local"],
        "tags": ["manual"],
    }
    glsl_shader(name = "opts_glsl", src = "opts.comp", std = "450core", **common)
    hlsl_shader(name = "opts_hlsl", src = "opts.hlsl", target = "cs_6_0", **common)
    slang_shader(name = "opts_slang", srcs = ["opts.slang"], profile = "glsl_450", target = "spirv", **common)

    # Relative order of the options in each command line.
    include = "vulkan/tests/inc"
    tests = {
        "glsl": [include, "-global", "-DX=1", "-std=450core", "-local"],
        "hlsl": [include, "-global", "cs_6_0", "X=1", "-local"],
        "slang": ["X=1", include, "-global", "glsl_450", "-local"],
    }
    for lang, expected in tests.items():
        _global_opts_test(
            name = "global_opts_{}_test".format(lang),
            expected = expected,
            target_under_test = ":opts_" + lang,
        )
    native.test_suite(
        name = name,
        tests = [":global_opts_{}_test".format(lang) for lang in tests],
    )
