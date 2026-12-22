load("@bazel_skylib//:bzl_library.bzl", "bzl_library")

bzl_library(
    name = "bzl_lib",
    visibility = ["//visibility:public"],
    deps = ["@bazel_lib//lib:repo_utils"],
)

bzl_library(
    name = "install",
    srcs = ["install.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":bzl_lib",
        ":resolve",
        ":sdk",
        "@bazel_lib//lib:repo_utils",
        "@bazel_skylib//lib:paths",
    ],
)

bzl_library(
    name = "glsl",
    srcs = ["glsl.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":common",
        ":stage",
        "//vulkan:providers",
        "@bazel_skylib//rules:common_settings",
    ],
)

bzl_library(
    name = "hlsl",
    srcs = ["hlsl.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":common",
        ":stage",
        "//vulkan:providers",
        "@bazel_skylib//rules:common_settings",
    ],
)

bzl_library(
    name = "shader_group",
    srcs = ["shader_group.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        "//vulkan:providers",
        "@bazel_skylib//lib:paths",
        "@rules_pkg//pkg:providers.bzl",
    ],
)

bzl_library(
    name = "slang",
    srcs = ["slang.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":common",
        ":stage",
        "//vulkan:providers",
        "@bazel_skylib//rules:common_settings",
    ],
)

bzl_library(
    name = "spirv_cross",
    srcs = ["spirv_cross.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":stage",
        "//vulkan:providers",
    ],
)

bzl_library(
    name = "spirv_tools",
    srcs = ["spirv_tools.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        "//vulkan:providers",
        "@bazel_lib//lib:paths",
        "@bazel_skylib//lib:shell",
    ],
)

bzl_library(
    name = "resolve",
    srcs = ["resolve.bzl"],
    visibility = ["//vulkan:__subpackages__"],
    deps = [
        ":bzl_lib",
        "@bazel_lib//lib:repo_utils",
    ],
)

bzl_library(
    name = "common",
    srcs = ["common.bzl"],
    visibility = ["//vulkan:__subpackages__"],
)

bzl_library(
    name = "sdk",
    srcs = ["sdk.bzl"],
    visibility = ["//vulkan:__subpackages__"],
)

bzl_library(
    name = "stage",
    srcs = ["stage.bzl"],
    visibility = ["//vulkan:__subpackages__"],
)
