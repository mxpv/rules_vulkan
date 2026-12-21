load("@buildifier_prebuilt//:rules.bzl", "buildifier")
load("@gazelle//:def.bzl", "gazelle", "gazelle_binary")
load("@rules_python//python:py_binary.bzl", "py_binary")
load("@rules_python//python:py_test.bzl", "py_test")
load("@stardoc//stardoc:stardoc.bzl", "stardoc")

buildifier(name = "fmt")

buildifier(
    name = "lint",
    lint_mode = "warn",
    mode = "check",
)

gazelle(
    name = "gazelle",
    gazelle = ":gazelle_bin",
    visibility = ["//:__pkg__"],
)

gazelle_binary(
    name = "gazelle_bin",
    languages = [
        "@bazel_skylib_gazelle_plugin//bzl",
    ],
)

genrule(
    name = "docs",
    srcs = [
        "docs_rules.md",
        "docs_extensions.md",
    ],
    outs = ["index.md"],
    cmd = "cat $(SRCS) > $@",
)

stardoc(
    name = "docs_extensions",
    out = "docs_extensions.md",
    input = "//vulkan:extensions.bzl",
    symbol_names = ["vulkan_sdk"],
    deps = ["//vulkan:extensions"],
)

stardoc(
    name = "docs_rules",
    out = "docs_rules.md",
    input = "//vulkan:defs.bzl",
    symbol_names = [
        # Rules
        "glsl_shader",
        "hlsl_shader",
        "slang_shader",
        "spirv_cross",
        "spirv_opt",
        "spirv_val_test",
        "local_sdk",
        "shader_group",

        # Toolchains
        "vulkan_toolchain",

        # Providers
        "ShaderInfo",
        "ShaderGroupInfo",
    ],
    deps = [
        "//vulkan:defs",
        "//vulkan:providers",
        "//vulkan:toolchains",
    ],
)

py_binary(
    name = "update_versions",
    srcs = ["update_versions.py"],
)

py_test(
    name = "test_update_versions",
    size = "small",
    srcs = [
        "test_update_versions.py",
        "update_versions.py",
    ],
    imports = ["."],
)
