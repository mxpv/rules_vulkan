"""Tests for the entry point names reported by slang_shader."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//vulkan/private:slang.bzl", "slang_entry")

def _slang_entry_test_impl(ctx):
    env = unittest.begin(ctx)

    for entry, target, opts, expected in [
        ("CSMain", "spirv", [], "main"),
        ("CSMain", "", ["-O2", "-target", "spirv"], "main"),
        ("CSMain", "spirv", ["-fvk-use-entrypoint-name"], "CSMain"),
        ("CSMain", "", ["-target", "spirv", "-fvk-use-entrypoint-name"], "CSMain"),
        ("CSMain", "metal", [], "CSMain"),
        ("CSMain", "", ["-target", "metal"], "CSMain"),
        # The rule doesn't know the entry points that slangc finds in the source.
        ("", "spirv", [], ""),
        ("", "", ["-target", "spirv"], ""),
    ]:
        asserts.equals(env, expected, slang_entry(entry, target, opts), "slangc {} {} {}".format(entry, target, opts))

    return unittest.end(env)

slang_entry_test = unittest.make(_slang_entry_test_impl)
