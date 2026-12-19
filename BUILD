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

stardoc(
    name = "docs",
    out = "index.md",
    input = "//vulkan:defs.bzl",
    symbol_names = [
        # Rules
        "glsl_shader",
        "hlsl_shader",
        "slang_shader",
        "spirv_cross",
        "spirv_opt",
        "spirv_val_test",
        "install_sdk",
        "local_sdk",
        "download_sdk",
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
