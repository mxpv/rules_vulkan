"""Tests for GLSL shader stage inference."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:glsl.bzl", "infer_glsl_stage")

def _glsl_stage_test_impl(ctx):
    env = unittest.begin(ctx)
    for filename, expected in [
        ("shader.vert", "vert"),
        ("lighting.frag.glsl", "frag"),
        ("particles.update.comp", "comp"),
        ("shader.mesh", "mesh"),
        ("shader.rchit", "rchit"),
        ("shader.glsl", None),
        ("shader.vert.bak", None),
        ("vert", None),
    ]:
        asserts.equals(env, expected, infer_glsl_stage(filename), filename)
    return unittest.end(env)

glsl_stage_test = unittest.make(_glsl_stage_test_impl)
