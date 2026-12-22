"""
Module extension to manage Vulkan SDKs.
"""

load("//vulkan/private:install.bzl", "linked_sdk", "local_sdk")
load("//vulkan/private:resolve.bzl", "PLATFORMS", "resolve_download")
load("//vulkan/private:sdk.bzl", "sdk")

_TOOLCHAIN_ATTRS = {
    "version": attr.string(
        mandatory = True,
        doc = """
            Vulkan SDK version to download and install.

            This expects a version in the format of `1.4.313.0` or `1.4.313`.
            When 3 components are provided, `.0` will be appended automatically to make it 4 components.

            Use `latest` for the newest version in the bundled `versions.json` that is available for the current
            platform. It may differ between platforms and changes only when you update `rules_vulkan`. Custom
            downloads require an exact version.
            """,
    ),
    "windows_components": attr.string_list(
        default = [],
        doc = """
            Optional Vulkan SDK components to install on Windows.

            These are passed to the installer between `--confirm-command install` and `copy_only=1`.

            Known components: `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`, `com.lunarg.vulkan.volk`,
            `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.debug`.
            """,
    ),
    "macos_components": attr.string_list(
        default = [],
        doc = """
            Optional Vulkan SDK components to install on macOS.

            These are passed to the installer after `--confirm-command install`.

            Known components: `com.lunarg.vulkan.usr`, `com.lunarg.vulkan.sdl2`, `com.lunarg.vulkan.glm`,
            `com.lunarg.vulkan.volk`, `com.lunarg.vulkan.vma`, `com.lunarg.vulkan.ios`,
            `com.lunarg.vulkan.kosmic`.

            To install MoltenVK with SDK 1.4.370 or later, set
            `macos_components = ["com.lunarg.vulkan.moltenvk"]`.
            """,
    ),
    "windows_skip_runtime": attr.bool(
        default = False,
        doc = """
            Skip downloading the Vulkan runtime on Windows. C++ targets still link against the SDK's
            `vulkan-1.lib`, but the system must provide `vulkan-1.dll` when running the application.
            """,
    ),
}

_TOOLCHAIN_ATTRS.update({
    host: attr.string_dict(
        doc = "Custom SDK download for `{}` with `url` and `sha` (SHA-256).".format(host) + (
            " Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled." if host.startswith("windows_") else ""
        ),
    )
    for host in PLATFORMS
})

def _is_new(generated, name, kwargs):
    """Records a repository. Returns False for an exact duplicate and fails on a conflict."""
    if name in generated:
        if generated[name] != kwargs:
            fail(
                ("Conflicting vulkan_sdk tags resolve to the " +
                 "same repository '{}' but request different attributes:\n" +
                 "  {}\n" +
                 "vs\n" +
                 "  {}\n" +
                 "Give one of the tags a distinct `name` to install both.").format(
                    name,
                    generated[name],
                    kwargs,
                ),
            )
        return False
    generated[name] = kwargs
    return True

def _vulkan_sdk_impl(ctx):
    generated = {}
    for mod in ctx.modules:
        for tag in mod.tags.toolchain:
            name = tag.name if tag.name else "vulkan_sdk_{}".format(tag.version)
            if not _is_new(generated, name, {k: getattr(tag, k) for k in _TOOLCHAIN_ATTRS}):
                continue

            # The repository name is part of the cache key. Derive it from the download, so that workspaces which
            # name their SDK differently can still share the files.
            download = resolve_download(ctx, tag)

            # An unknown version may not be valid in a repository name. Leave it out to report the actual error.
            label = "invalid" if download["error"] else download["version"]
            sdk_name = "sdk_{}_{}".format(label, hash(repr(download)))
            if _is_new(generated, sdk_name, download):
                sdk(name = sdk_name, **download)
            linked_sdk(name = name, sdk = "@{}//:BUILD".format(sdk_name))
        for tag in mod.tags.local:
            kwargs = {"path": tag.path, "version": tag.version}
            if _is_new(generated, tag.name, kwargs):
                local_sdk(name = tag.name, **kwargs)

    return ctx.extension_metadata(
        reproducible = True,
    )

_toolchain_tag = tag_class(
    doc = "Download and install a Vulkan SDK.",
    attrs = dict(_TOOLCHAIN_ATTRS, **{
        "name": attr.string(
            doc = """
            Optional repository name alias.

            If not specified, will use "vulkan_sdk_{version}".
            """,
        ),
    }),
)

vulkan_sdk = module_extension(
    implementation = _vulkan_sdk_impl,
    doc = """
    Module extension to manage Vulkan SDKs.

    **Downloading an SDK**

    Downloads and installs the Vulkan SDK for the current platform (Windows, Linux, macOS).

    To use a mirror, provide one dictionary per host OS and architecture. Keep the original
    runtime ZIP filename on Windows. If any mirror is configured, the current host must have
    an entry. Omit all mirror entries to use the bundled `versions.json`.

    ```bazel
    vulkan_sdk.toolchain(
        name = "vk_sdk",
        version = "1.4.313",
        linux_amd64 = {
            "url": "https://mirror.example/vulkansdk-linux-x86_64-1.4.313.0.tar.xz",
            "sha": "4e957b66ade85eeaee95932aa7e3b45aea64db373c58a5eaefc8228cc71445c2",
        },
    )
    ```

    These rely on command line installation described in "Getting started" docs on LunarG.
    - https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html

    **Running Vulkan applications and tests**

    Pass `VULKAN_ENV` to `cc_binary` or `cc_test` to set `VULKAN_SDK` and `VK_ADD_LAYER_PATH` for local runs.
    On Linux it also sets `LD_LIBRARY_PATH` to the SDK library directories.

    ```bazel
    load("@rules_cc//cc:cc_binary.bzl", "cc_binary")
    load("@vk_sdk//:env.bzl", "VULKAN_ENV")

    cc_binary(
        name = "app",
        srcs = ["main.c"],
        env = VULKAN_ENV,
        deps = ["@vk_sdk//:vulkan"],
    )
    ```

    **Choosing a Vulkan driver**

    By default, applications use the drivers installed on the system. On macOS, `VULKAN_ENV` also adds
    a driver from the SDK by setting `VK_ADD_DRIVER_FILES`. It adds **KosmicKrisp** if its manifest is
    present, even if MoltenVK is also installed, and **MoltenVK** otherwise. Bazel does not check that
    KosmicKrisp can run, which requires Apple Silicon, macOS 26 or later and Metal 4.

    To use one specific driver, set `VK_DRIVER_FILES` to the absolute path of its manifest. The Vulkan
    loader then ignores all other drivers, so results don't depend on what the system has installed.
    For example, run tests with a CPU driver such as lavapipe or SwiftShader on a machine without a GPU:

    ```bash
    bazel test --test_env=VK_DRIVER_FILES=/path/to/driver_icd.json //...
    VK_DRIVER_FILES=/path/to/driver_icd.json bazel run //:app
    ```

    `bazel run` also picks up `VK_DRIVER_FILES`, or the older `VK_ICD_FILENAMES`, if your shell already
    sets it. The loader ignores all these variables in elevated processes, such as Windows CI jobs that
    run as administrator.

    To change the default for a single target, override `VK_ADD_DRIVER_FILES` in its `env`. Setting
    `VK_DRIVER_FILES` there instead locks the target to one driver, even if the command line sets another.
    `MOLTENVK_ICD` and `KOSMICKRISP_ICD` contain absolute manifest paths or an empty string when
    unavailable. On SDK 1.4.370 or later, request MoltenVK with
    `macos_components = ["com.lunarg.vulkan.moltenvk"]`.

    ```bazel
    load("@vk_sdk//:env.bzl", "MOLTENVK_ICD", "VULKAN_ENV")

    app_env = dict(VULKAN_ENV, VK_ADD_DRIVER_FILES = MOLTENVK_ICD) if MOLTENVK_ICD else VULKAN_ENV
    ```
    """,
    tag_classes = {
        "local": tag_class(
            doc = "Use an installed Vulkan SDK without downloading or installing components.",
            attrs = {
                "name": attr.string(mandatory = True, doc = "Repository name for the local SDK."),
                "path": attr.string(doc = "Absolute SDK root. Defaults to VULKAN_SDK."),
                "version": attr.string(doc = "Optional required Vulkan header version or exact SDK release."),
            },
        ),
        "toolchain": _toolchain_tag,
    },
    os_dependent = True,
    arch_dependent = True,
)
