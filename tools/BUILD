load("@rules_python//python:py_binary.bzl", "py_binary")
load("@rules_python//python:py_test.bzl", "py_test")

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
