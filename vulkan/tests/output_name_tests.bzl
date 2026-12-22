"""Tests for the default output extensions of shader rules."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:glsl.bzl", "glsl_extension")
load("//vulkan/private:slang.bzl", "slang_extension")

def _output_name_test_impl(ctx):
    env = unittest.begin(ctx)

    for opts, expected in [
        ([], ".spv"),
        (["-g", "-MD", "-mfmt=bin"], ".spv"),
        (["-g", "-S"], ".out"),
        (["-E"], ".out"),
        (["-mfmt=num"], ".out"),
    ]:
        asserts.equals(env, expected, glsl_extension(opts), "glslc {}".format(opts))

    for target, profile, opts, expected in [
        ("spirv", "", [], ".spv"),
        ("spirv", "", ["-O2"], ".spv"),
        ("", "", ["-O2", "-target", "spirv"], ".spv"),
        ("spirv-asm", "", [], ".out"),
        ("glsl", "", ["-capability", "spirv"], ".out"),
        ("", "", ["-target", "metal"], ".out"),
        # slangc infers a missing target from the output extension.
        ("", "", [], ".out"),
        ("", "", ["-emit-ir"], ".slang-module"),
        ("", "", ["-O2", "-emit-ir"], ".slang-module"),
        # A target or a profile makes slangc write compiled code, even with -emit-ir.
        ("spirv", "", ["-emit-ir"], ".spv"),
        ("metal", "", ["-emit-ir"], ".out"),
        ("", "", ["-emit-ir", "-target", "spirv"], ".spv"),
        ("", "", ["-target", "hlsl", "-emit-ir"], ".out"),
        ("", "glsl_450", ["-emit-ir"], ".out"),
        ("", "", ["-emit-ir", "-profile", "glsl_450"], ".out"),
    ]:
        asserts.equals(env, expected, slang_extension(target, profile, opts), "slangc {} {} {}".format(target, profile, opts))

    return unittest.end(env)

output_name_test = unittest.make(_output_name_test_impl)
