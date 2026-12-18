"""Analysis tests for shader packaging without an installed SDK."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@rules_pkg//pkg:providers.bzl", "PackageFilesInfo")
load("//vulkan:defs.bzl", "ShaderInfo", "shader_group")

def _shader_impl(ctx):
    binary = ctx.actions.declare_file(ctx.label.name + "/shader.spv")
    ctx.actions.write(binary, "")
    return [DefaultInfo(files = depset([binary])), ShaderInfo(binary = binary)]

_shader = rule(implementation = _shader_impl)

def _collision_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, "both map to 'shaders/shader.spv'")
    return analysistest.end(env)

_collision_test = analysistest.make(_collision_test_impl, expect_failure = True)

def _prefix_test_impl(ctx):
    env = analysistest.begin(ctx)
    group = analysistest.target_under_test(env)
    files = group[PackageFilesInfo].dest_src_map
    asserts.equals(env, ["shaders/a/shader.spv", "shaders/b/shader.spv"], sorted(files.keys()))
    asserts.equals(env, 2, len(group[DefaultInfo].files.to_list()))
    return analysistest.end(env)

_prefix_test = analysistest.make(_prefix_test_impl)

def shader_group_tests(name):
    """Exercise direct and nested outputs with identical basenames.

    Args:
        name: Test suite name.
    """
    for prefix in ["a", "b"]:
        _shader(name = prefix)
        shader_group(name = prefix + "_group", deps = [":" + prefix], pkg_prefix = prefix)

    shader_group(name = "unprefixed", deps = [":a"])
    for case, deps in {
        "direct": [":a", ":b"],
        "nested": [":b", ":unprefixed"],
    }.items():
        shader_group(
            name = case,
            deps = deps,
            pkg_prefix = "shaders",
            tags = ["manual"],
        )
        _collision_test(name = case + "_collision_test", target_under_test = ":" + case)

    shader_group(
        name = "prefixed",
        deps = [":a_group", ":b_group"],
        pkg_prefix = "shaders",
    )
    _prefix_test(name = "prefix_test", target_under_test = ":prefixed")
    native.test_suite(
        name = name,
        tests = [":direct_collision_test", ":nested_collision_test", ":prefix_test"],
    )
