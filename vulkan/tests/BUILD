load(":glsl_tests.bzl", "glsl_stage_test")
load(":install_tests.bzl", "install_tests")
load(":shader_group_tests.bzl", "shader_group_tests")
load(":spirv_tools_tests.bzl", "spirv_tools_tests")
load(":stage_tests.bzl", "normalize_stage_test")
load(":versions_tests.bzl", "versions_test_suite")

glsl_stage_test(name = "glsl_stage_test")

install_tests(name = "install_tests")

shader_group_tests(name = "shader_group_tests")

spirv_tools_tests(name = "spirv_tools_tests")

normalize_stage_test(name = "normalize_stage_test")

versions_test_suite(name = "version_tests")
