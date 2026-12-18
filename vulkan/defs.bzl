"""
Definitions for the Vulkan SDK Bazel rules.
"""

load("//vulkan/private:glsl.bzl", _glsl_shader = "glsl_shader")
load("//vulkan/private:hlsl.bzl", _hlsl_shader = "hlsl_shader")
load("//vulkan/private:install.bzl", _INSTALL_ATTRS = "INSTALL_ATTRS", _install_sdk = "install_sdk", _local_sdk = "local_sdk")
load("//vulkan/private:shader_group.bzl", _shader_group = "shader_group")
load("//vulkan/private:slang.bzl", _slang_shader = "slang_shader")
load("//vulkan/private:spirv_cross.bzl", _spirv_cross = "spirv_cross")
load("//vulkan/private:spirv_tools.bzl", _spirv_opt = "spirv_opt", _spirv_val_test = "spirv_val_test")
load(":providers.bzl", _ShaderGroupInfo = "ShaderGroupInfo", _ShaderInfo = "ShaderInfo")
load(":toolchains.bzl", _vulkan_toolchain = "vulkan_toolchain")

INSTALL_ATTRS = _INSTALL_ATTRS
install_sdk = _install_sdk
local_sdk = _local_sdk

# Backwards-compatible aliases.
DOWNLOAD_ATTRS = _INSTALL_ATTRS
download_sdk = _install_sdk

hlsl_shader = _hlsl_shader
slang_shader = _slang_shader
glsl_shader = _glsl_shader
shader_group = _shader_group
spirv_cross = _spirv_cross
spirv_opt = _spirv_opt
spirv_val_test = _spirv_val_test

ShaderInfo = _ShaderInfo
ShaderGroupInfo = _ShaderGroupInfo

vulkan_toolchain = _vulkan_toolchain
