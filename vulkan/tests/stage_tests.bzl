"""Tests for shader stage names."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:stage.bzl", "hlsl_stage", "normalize_stage")

def _normalize_stage_test_impl(ctx):
    env = unittest.begin(ctx)
    for stage, expected in [
        ("compute", "comp"),
        # Different names of the same stage in GLSL, HLSL and Slang.
        ("fragment", "frag"),
        ("pixel", "frag"),
        ("tesscontrol", "tesc"),
        ("hull", "tesc"),
        ("closest", "rchit"),
        ("closesthit", "rchit"),
        # Short names don't change.
        ("frag", "frag"),
        ("mesh", "mesh"),
        # Unrecognized and missing stages.
        ("dispatch", "dispatch"),
        ("", None),
        (None, None),
    ]:
        asserts.equals(env, expected, normalize_stage(stage), stage)
    return unittest.end(env)

normalize_stage_test = unittest.make(_normalize_stage_test_impl)

def _hlsl_stage_test_impl(ctx):
    env = unittest.begin(ctx)
    for target, expected in [
        ("vs_6_0", "vert"),
        ("ps_6_0", "frag"),
        ("cs_6_0", "comp"),
        ("as_6_5", "task"),
        # Libraries can contain several stages.
        ("lib_6_3", None),
    ]:
        asserts.equals(env, expected, hlsl_stage(target), target)
    return unittest.end(env)

hlsl_stage_test = unittest.make(_hlsl_stage_test_impl)
