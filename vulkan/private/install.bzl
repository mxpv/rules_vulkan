"""
Vulkan SDK installer.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")
load("@bazel_skylib//lib:paths.bzl", "paths")
load(":resolve.bzl", "PLATFORMS", "find_exact", "normalize_version", "resolve_platform")
load(":sdk_files.bzl", "MACOS_ICDS", "install_files")

# Shared attributes between install_sdk rule and the module extension tag class.
INSTALL_ATTRS = {
    "version": attr.string(
        mandatory = True,
        doc = """
            Vulkan SDK version to download and install.

            This expects a version in the format of `1.4.313.0` or `1.4.313`.
            When 3 components are provided, `.0` will be appended automatically to make it 4 components.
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

INSTALL_ATTRS.update({
    host: attr.string_dict(
        doc = "Custom SDK download for `{}` with `url` and `sha` (SHA-256).".format(host) + (
            " Include `runtime_url` and `runtime_sha` unless `windows_skip_runtime` is enabled." if host.startswith("windows_") else ""
        ),
    )
    for host in PLATFORMS
})

def _installed(ctx, sdk, name, watch = True):
    path = sdk.get_child(name)
    if watch:
        ctx.watch(path)
    return path.exists

def macos_icds(ctx, sdk, local = False):
    """Find installed driver manifests in a macOS SDK.

    Args:
        ctx: Repository context.
        sdk: Path to the SDK root.
        local: Watch both manifest paths for changes in a local SDK.

    Returns:
        Absolute manifest paths keyed by driver name.
    """
    root = str(ctx.path("sdk"))
    return {
        driver: root + "/" + path
        for driver, path in MACOS_ICDS.items()
        if _installed(ctx, sdk, path, watch = local)
    }

_VMA_TARGET = """\
cc_library(
    name = "vma_headers",
    hdrs = glob(["sdk/include/vma/**/*.h"]),
    includes = ["sdk/include"],
    deps = [":vulkan_headers"],
)"""

_VOLK_TARGET = """\
cc_library(
    name = "volk",
    srcs = select({
        "@platforms//os:windows": ["sdk/Lib/volk.lib"],
        "//conditions:default": ["sdk/lib/libvolk.a"],
    }),
    hdrs = glob(["sdk/include/volk/**/*.h"]),
    includes = ["sdk/include"],
    deps = [":vulkan_headers"],
)"""

def mirror_downloads(host, attrs):
    """Select the mirror for the host, or use the bundled catalog if none are configured.

    Args:
        host: OS and architecture as returned by repo_utils.platform.
        attrs: SDK installation attributes.

    Returns:
        A tuple of the host's download dictionary and an error. Both are None for the bundled catalog.
    """
    if not any([getattr(attrs, key) for key in PLATFORMS]):
        return None, None

    downloads = getattr(attrs, host, None)
    if not downloads:
        return None, "Missing custom SDK download for '{}'".format(host)

    required = ["url", "sha"]
    if host.startswith("windows_") and not attrs.windows_skip_runtime:
        required.extend(["runtime_url", "runtime_sha"])
    for key in required:
        if not downloads.get(key):
            return None, "Custom SDK download for '{}' requires '{}'".format(host, key)
    return downloads, None

def resolve_download(ctx, attrs):
    """Find what to download for the current host.

    Args:
        ctx: Repository or module extension context.
        attrs: SDK installation attributes.

    Returns:
        A dictionary with all attributes of `sdk_files`. Problems are stored in `error` instead of failing here,
        because the extension also evaluates SDKs that the build doesn't use.
    """
    version = normalize_version(attrs.version)
    host = repo_utils.platform(ctx)
    urls = None
    if host not in PLATFORMS:
        error = "Unsupported Vulkan SDK platform: {}".format(host)
    else:
        urls, error = mirror_downloads(host, attrs)
        if not urls and not error:
            urls, error = find_exact(ctx, version, PLATFORMS[host][0])
    urls = urls or {}

    windows = host.startswith("windows_")
    runtime = windows and not attrs.windows_skip_runtime
    if not error:
        # Files without a checksum must not end up in the shared cache.
        required = ["url", "sha"] + (["runtime_url", "runtime_sha"] if runtime else [])
        missing = [key for key in required if not urls.get(key)]
        if missing:
            error = "Vulkan SDK {} for '{}' is missing {}".format(version, host, ", ".join(missing))

    components = []
    if windows:
        components = attrs.windows_components
    elif host.startswith("darwin_"):
        components = attrs.macos_components

    return {
        "components": components,
        "error": error or "",
        "host": host,
        "runtime_sha": urls.get("runtime_sha", "") if runtime else "",
        "runtime_url": urls.get("runtime_url", "") if runtime else "",
        "sha": urls.get("sha", ""),
        "url": urls.get("url", ""),
        "version": version,
    }

def _generate_sdk(ctx, components):
    """Generates targets and environment for the SDK in the `sdk` directory."""
    _, _, cpu = resolve_platform(ctx)

    # The Linux archive bundles both optional components.
    linux = repo_utils.is_linux(ctx)
    _write_sdk(
        ctx,
        cpu,
        has_vma = linux or "com.lunarg.vulkan.vma" in components,
        has_volk = linux or "com.lunarg.vulkan.volk" in components,
        skip_runtime = ctx.attr.windows_skip_runtime,
        icds = macos_icds(ctx, ctx.path("sdk")) if repo_utils.is_darwin(ctx) else {},
    )

def _install_impl(ctx):
    sdk = struct(**resolve_download(ctx, ctx.attr))
    install_files(ctx, sdk)
    _generate_sdk(ctx, sdk.components)

def _linked_sdk_impl(ctx):
    ctx.symlink(ctx.path(ctx.attr.files).dirname.get_child("sdk"), "sdk")
    _generate_sdk(ctx, ctx.attr.components)

linked_sdk = repository_rule(
    implementation = _linked_sdk_impl,
    doc = """
    Generates the same repository as `install_sdk` on top of an SDK downloaded by `sdk_files`.

    This repository contains absolute paths, so each workspace has its own.
    """,
    attrs = {
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
        "components": attr.string_list(doc = "Optional components installed on the current host."),
        "files": attr.label(mandatory = True, doc = "BUILD file at the root of the `sdk_files` repository."),
        "windows_skip_runtime": attr.bool(doc = "The SDK was downloaded without the Windows runtime."),
    },
)

def inspect_local_sdk(ctx, sdk):
    """Check the SDK layout and track files that affect the generated targets.

    Args:
        ctx: Repository context.
        sdk: Path to the SDK root.

    Returns:
        Missing required files and availability of optional components.
    """

    def installed(name):
        return _installed(ctx, sdk, name)

    windows = repo_utils.is_windows(ctx)
    binary = "Bin/{}.exe" if windows else "bin/{}"
    required = ["include/vulkan/vulkan.h", "include/vulkan/vulkan_core.h"] + [
        binary.format(tool)
        for tool in ["glslc", "dxc", "slangc", "spirv-cross"]
    ]
    if windows:
        required.append("Lib/vulkan-1.lib")
    else:
        required.append("lib/libvulkan.dylib" if repo_utils.is_darwin(ctx) else "lib/libvulkan.so")

    volk_lib = "Lib/volk.lib" if windows else "lib/libvolk.a"
    return struct(
        missing = [f for f in required if not installed(f)],
        has_vma = installed("include/vma/vk_mem_alloc.h"),
        has_volk = installed("include/volk/volk.h") and installed(volk_lib),
    )

def header_version(header):
    """Extract the Vulkan version from the generated header macros.

    Args:
        header: Contents of vulkan_core.h.

    Returns:
        The major.minor.patch version, or None for an unrecognized header.
    """
    patch = header.partition("#define VK_HEADER_VERSION ")[2].partition("\n")[0].strip()
    complete = header.partition("#define VK_HEADER_VERSION_COMPLETE ")[2].partition("\n")[0]
    parts = complete.partition("VK_MAKE_API_VERSION(")[2].partition(")")[0].split(",")
    if len(parts) != 4 or not patch.isdigit():
        return None
    return ".".join([parts[1].strip(), parts[2].strip(), patch])

def _check_local_version(ctx, sdk, version):
    parts = version.split(".")
    if len(parts) not in (3, 4) or not all([part.isdigit() for part in parts]):
        fail("Expected a Vulkan SDK version of the form X.Y.Z or X.Y.Z.W, got '{}'".format(version))
    actual = header_version(ctx.read(sdk.get_child("include/vulkan/vulkan_core.h")))
    if not actual:
        fail("Cannot determine the Vulkan header version at '{}'".format(sdk))
    if actual != ".".join(parts[:3]):
        fail("Expected Vulkan SDK {}, found headers for {} at '{}'".format(version, actual, sdk))
    if len(parts) == 3:
        return

    # Vulkan headers don't identify the SDK packaging revision.
    root = sdk.dirname if repo_utils.is_darwin(ctx) else sdk
    manifest = root.get_child("components.xml")
    release = ""
    if manifest.exists:
        package = ctx.read(manifest).partition("<Name>com.lunarg.vulkan</Name>")[2].partition("</Package>")[0]
        release = package.partition("<Version>")[2].partition("</Version>")[0].strip()
    if not release:
        fail("Cannot verify SDK revision {} without LunarG metadata at '{}'. Use {} to check only the headers.".format(version, manifest, actual))
    if release != version:
        fail("Expected Vulkan SDK {}, found {} at '{}'".format(version, release, sdk))

def _local_sdk_impl(ctx):
    _, _, cpu = resolve_platform(ctx)
    root = ctx.attr.path or ctx.os.environ.get("VULKAN_SDK")
    if not root:
        fail("Set VULKAN_SDK or specify path in vulkan_sdk.local() to import an installed Vulkan SDK.")
    if not paths.is_absolute(root.replace("\\", "/")):
        fail("Expected an absolute Vulkan SDK path, got '{}'".format(root))

    sdk = ctx.path(root)
    if not sdk.exists:
        fail("Vulkan SDK directory does not exist at '{}'".format(sdk))
    layout = inspect_local_sdk(ctx, sdk)
    if layout.missing:
        fail("Incomplete Vulkan SDK at '{}'. Missing {}".format(sdk, ", ".join(layout.missing)))
    if ctx.attr.version:
        _check_local_version(ctx, sdk, ctx.attr.version)

    ctx.symlink(sdk, "sdk")
    icds = macos_icds(ctx, sdk, local = True) if repo_utils.is_darwin(ctx) else {}
    _write_sdk(ctx, cpu, has_vma = layout.has_vma, has_volk = layout.has_volk, skip_runtime = True, icds = icds)

def vulkan_env(os, sdk_root, icds = {}):
    """Configures Vulkan applications and tests for the host SDK.

    Args:
        os: SDK host OS (windows, linux or macos).
        sdk_root: Absolute path to the SDK.
        icds: Installed macOS driver manifests keyed by driver name.

    Returns:
        A dictionary of environment variables for the target's `env` attribute.
    """
    env = {
        "VULKAN_SDK": sdk_root,
        "VK_ADD_LAYER_PATH": sdk_root + ("/Bin" if os == "windows" else "/share/vulkan/explicit_layer.d"),
    }
    if os == "linux":
        env["LD_LIBRARY_PATH"] = sdk_root + "/lib"
    elif os == "macos" and icds:
        env["VK_DRIVER_FILES"] = icds.get("kosmickrisp") or icds["moltenvk"]
    return env

def _write_sdk(ctx, cpu, has_vma, has_volk, skip_runtime, icds):
    sdk_root = str(ctx.path("sdk"))
    os = "macos" if repo_utils.is_darwin(ctx) else repo_utils.os(ctx)
    ctx.template("BUILD", ctx.attr.build_file, executable = False, substitutions = {
        "{os}": os,
        "{cpu}": cpu,
        "{sdk_root}": sdk_root,
        "{windows_skip_runtime}": str(skip_runtime),
        "{vma_target}": _VMA_TARGET if has_vma else "",
        "{volk_target}": _VOLK_TARGET if has_volk else "",
    })

    ctx.file("env.bzl", content = "\n".join([
        '"""Auto-generated SDK environment."""',
        "",
        "VULKAN_ENV = " + repr(vulkan_env(os, sdk_root, icds)),
        'VULKAN_SDK = VULKAN_ENV["VULKAN_SDK"]',
        'VALIDATION_LAYER_PATH = VULKAN_ENV["VK_ADD_LAYER_PATH"]',
        "KOSMICKRISP_ICD = " + repr(icds.get("kosmickrisp", "")),
        "MOLTENVK_ICD = " + repr(icds.get("moltenvk", "")),
        "",
    ]))

local_sdk = repository_rule(
    implementation = _local_sdk_impl,
    local = True,
    environ = ["VULKAN_SDK"],
    doc = """
    Imports an installed Vulkan SDK from an absolute path or the VULKAN_SDK
    environment variable. The SDK must contain the Vulkan headers, loader
    library, glslc, dxc, slangc and spirv-cross. Windows uses the system runtime.

    The generated `env.bzl` exports the same `VULKAN_ENV`, `KOSMICKRISP_ICD` and `MOLTENVK_ICD` as `install_sdk`.
    """,
    attrs = {
        "path": attr.string(doc = "Absolute SDK root. Defaults to the VULKAN_SDK environment variable."),
        "version": attr.string(doc = "Check X.Y.Z against Vulkan headers. X.Y.Z.W also requires matching LunarG installer metadata."),
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
    },
)

install_sdk = repository_rule(
    implementation = _install_impl,
    doc = """
    Downloads and installs the Vulkan SDK for the current platform (Windows, Linux, macOS).

    To use a mirror, provide one dictionary per host OS and architecture. Keep the original
    runtime ZIP filename on Windows. If any mirror is configured, the current host must have
    an entry. Omit all mirror entries to use the bundled `versions.json`.

    ```bazel
    vulkan_sdk.toolchain(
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
    On Linux it also sets `LD_LIBRARY_PATH` to the SDK library directory.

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

    **Choosing a macOS driver**

    For both downloaded and local SDKs, `VULKAN_ENV` sets `VK_DRIVER_FILES` to **KosmicKrisp**
    whenever its manifest is present, even if MoltenVK is also installed. Otherwise it selects
    **MoltenVK**. If neither manifest exists, the loader uses its normal discovery paths.

    KosmicKrisp requires Apple Silicon, macOS 26 or later and Metal 4. Bazel checks only the
    manifests. If KosmicKrisp cannot run, the loader does not automatically retry with MoltenVK.

    `MOLTENVK_ICD` and `KOSMICKRISP_ICD` contain absolute manifest paths or an empty string
    when unavailable. To prefer MoltenVK, pass `env = app_env` to the target. On SDK 1.4.370
    or later, request MoltenVK with `macos_components = ["com.lunarg.vulkan.moltenvk"]`.

    ```bazel
    load("@vk_sdk//:env.bzl", "MOLTENVK_ICD", "VULKAN_ENV")

    app_env = dict(VULKAN_ENV, VK_DRIVER_FILES = MOLTENVK_ICD) if MOLTENVK_ICD else VULKAN_ENV
    ```
    """,
    attrs = dict(INSTALL_ATTRS, **{
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
    }),
)
