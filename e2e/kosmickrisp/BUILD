load("@rules_cc//cc:cc_test.bzl", "cc_test")
load("@vk_sdk//:env.bzl", "KOSMICKRISP_ICD", "VULKAN_ENV")

_DRIVER = "@vk_sdk//:sdk/lib/libvulkan_kosmickrisp.dylib"

_MANIFEST = "@vk_sdk//:sdk/share/vulkan/icd.d/libkosmickrisp_icd.json"

# Checks that the SDK ships KosmicKrisp and that the Vulkan loader can load it. Creating an instance does not
# need a Metal 4 GPU, so this runs on CI runners without one. If VK_DRIVER_FILES is set, checks that it replaces
# KosmicKrisp instead.
cc_test(
    name = "kosmickrisp",
    srcs = ["kosmickrisp_test.c"],
    args = [
        "$(rootpath %s)" % _DRIVER,
        KOSMICKRISP_ICD,
    ],
    data = [
        _DRIVER,
        _MANIFEST,
    ],
    env = VULKAN_ENV,
    target_compatible_with = [
        "@platforms//os:macos",
        "@platforms//cpu:aarch64",
    ],
    deps = ["@vk_sdk//:vulkan"],
)
