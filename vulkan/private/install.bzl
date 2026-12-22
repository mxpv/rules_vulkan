"""
Repositories with targets for downloaded and local Vulkan SDKs.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")
load("@bazel_skylib//lib:paths.bzl", "paths")
load(":resolve.bzl", "resolve_cpu")
load(":sdk.bzl", "MACOS_ICDS")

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

def _optional_components(ctx, sdk, watch):
    """Check which optional libraries are installed."""
    volk_lib = "Lib/volk.lib" if repo_utils.is_windows(ctx) else "lib/libvolk.a"
    return struct(
        has_vma = _installed(ctx, sdk, "include/vma/vk_mem_alloc.h", watch),
        has_volk = _installed(ctx, sdk, "include/volk/volk.h", watch) and _installed(ctx, sdk, volk_lib, watch),
    )

def _linked_sdk_impl(ctx):
    ctx.symlink(ctx.path(ctx.attr.sdk).dirname.get_child("sdk"), "sdk")
    sdk = ctx.path("sdk")
    components = _optional_components(ctx, sdk, watch = False)
    _write_sdk(
        ctx,
        has_vma = components.has_vma,
        has_volk = components.has_volk,
        skip_runtime = not sdk.get_child("runtime").exists,
        icds = macos_icds(ctx, sdk) if repo_utils.is_darwin(ctx) else {},
    )

linked_sdk = repository_rule(
    implementation = _linked_sdk_impl,
    doc = """
    Links an SDK downloaded by the `sdk` rule and generates its targets, toolchain and `env.bzl`.

    This repository contains absolute paths, so each workspace has its own.
    """,
    attrs = {
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
        "sdk": attr.label(mandatory = True, doc = "BUILD file at the root of the downloaded SDK repository."),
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
    windows = repo_utils.is_windows(ctx)
    binary = "Bin/{}.exe" if windows else "bin/{}"
    required = ["include/vulkan/vulkan.h", "include/vulkan/vulkan_core.h"] + [
        binary.format(tool)
        for tool in ["glslc", "dxc", "slangc", "spirv-cross"]
    ]
    if windows:
        required.append("Lib/vulkan-1.lib")
    elif repo_utils.is_darwin(ctx):
        required.append("lib/libvulkan.dylib")
    elif not _installed(ctx, sdk, "lib/VulkanLoader/lib/libvulkan.so"):
        # SDKs before 1.4.350 keep the loader next to other libraries.
        required.append("lib/libvulkan.so")

    components = _optional_components(ctx, sdk, watch = True)
    return struct(
        missing = [f for f in required if not _installed(ctx, sdk, f)],
        has_vma = components.has_vma,
        has_volk = components.has_volk,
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
    _write_sdk(ctx, has_vma = layout.has_vma, has_volk = layout.has_volk, skip_runtime = True, icds = icds)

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
        # The loader has its own directory since SDK 1.4.350. Older SDKs keep it in lib.
        env["LD_LIBRARY_PATH"] = "{0}/lib/VulkanLoader/lib:{0}/lib".format(sdk_root)
    elif os == "macos" and icds:
        # The loader ignores this if VK_DRIVER_FILES is set, so users can still choose another driver.
        env["VK_ADD_DRIVER_FILES"] = icds.get("kosmickrisp") or icds["moltenvk"]
    return env

def _write_sdk(ctx, has_vma, has_volk, skip_runtime, icds):
    sdk_root = str(ctx.path("sdk"))
    os = "macos" if repo_utils.is_darwin(ctx) else repo_utils.os(ctx)
    ctx.template("BUILD", ctx.attr.build_file, executable = False, substitutions = {
        "{os}": os,
        "{cpu}": resolve_cpu(ctx),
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

    The generated `env.bzl` exports the same `VULKAN_ENV`, `KOSMICKRISP_ICD` and `MOLTENVK_ICD` as a downloaded SDK.
    """,
    attrs = {
        "path": attr.string(doc = "Absolute SDK root. Defaults to the VULKAN_SDK environment variable."),
        "version": attr.string(doc = "Check X.Y.Z against Vulkan headers. X.Y.Z.W also requires matching LunarG installer metadata."),
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
    },
)
