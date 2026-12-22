"""Tests for shader stage normalization."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:common.bzl", "normalize_stage")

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
