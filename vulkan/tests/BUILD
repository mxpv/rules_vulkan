load(":global_opts_tests.bzl", "global_opts_tests")
load(":glsl_tests.bzl", "glsl_stage_test")
load(":install_tests.bzl", "install_tests")
load(":output_name_tests.bzl", "output_name_test")
load(":shader_group_tests.bzl", "shader_group_tests")
load(":slang_tests.bzl", "slang_entry_test")
load(":spirv_tools_tests.bzl", "spirv_tools_tests")
load(":stage_tests.bzl", "hlsl_stage_test", "normalize_stage_test")
load(":versions_tests.bzl", "versions_test_suite")

global_opts_tests(name = "global_opts_tests")

glsl_stage_test(name = "glsl_stage_test")

install_tests(name = "install_tests")

output_name_test(name = "output_name_test")

shader_group_tests(name = "shader_group_tests")

slang_entry_test(name = "slang_entry_test")

spirv_tools_tests(name = "spirv_tools_tests")

hlsl_stage_test(name = "hlsl_stage_test")

normalize_stage_test(name = "normalize_stage_test")

versions_test_suite(name = "version_tests")
