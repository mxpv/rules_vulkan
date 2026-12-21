load("@bazel_skylib//:bzl_library.bzl", "bzl_library")

exports_files([
    "defs.bzl",
    "extensions.bzl",
])

toolchain_type(
    name = "toolchain_type",
    visibility = ["//visibility:public"],
)

bzl_library(
    name = "defs",
    srcs = ["defs.bzl"],
    visibility = ["//visibility:public"],
    deps = [
        ":providers",
        ":toolchains",
        "//vulkan/private:bzl_lib",
        "//vulkan/private:glsl",
        "//vulkan/private:hlsl",
        "//vulkan/private:install",
        "//vulkan/private:shader_group",
        "//vulkan/private:slang",
        "//vulkan/private:spirv_cross",
        "//vulkan/private:spirv_tools",
    ],
)

bzl_library(
    name = "extensions",
    srcs = ["extensions.bzl"],
    visibility = ["//visibility:public"],
    deps = [
        "//vulkan/private:install",
        "//vulkan/private:resolve",
        "//vulkan/private:sdk",
    ],
)

bzl_library(
    name = "providers",
    srcs = ["providers.bzl"],
    visibility = ["//visibility:public"],
)

bzl_library(
    name = "toolchains",
    srcs = ["toolchains.bzl"],
    visibility = ["//visibility:public"],
)
