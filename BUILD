load("@buildifier_prebuilt//:rules.bzl", "buildifier")
load("@gazelle//:def.bzl", "gazelle", "gazelle_binary")
load("@stardoc//stardoc:stardoc.bzl", "stardoc")

exports_files(["LICENSE"])

buildifier(name = "fmt")

buildifier(
    name = "lint",
    lint_mode = "warn",
    mode = "check",
)

gazelle(
    name = "gazelle",
    gazelle = ":gazelle_bin",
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
