"""
Vulkan SDK installer.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")
load("@bazel_skylib//lib:paths.bzl", "paths")
load(":resolve.bzl", "PLATFORMS", "find_exact", "normalize_version", "resolve_platform")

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

def _exec(ctx, cmd):
    """Runs cmd and fails the repo rule on non-zero exit, dumping captured output to the log.

    When the bundled installer fails (e.g. LunarG HTTP is unreachable), `ctx.execute` does not
    mark the repo as broken on its own — so the rule keeps running, writes a BUILD file, creates
    a dangling `sdk` symlink, and Bazel records the fetch as successful. The user then sees a
    confusing downstream error (e.g. an empty-glob failure in the generated BUILD file).

    Calling `fail()` on non-zero exit both surfaces the captured stdout/stderr and tells Bazel
    the fetch failed, so the next build re-runs the rule from scratch.
    """
    result = ctx.execute(cmd)
    if result.return_code != 0:
        fail("\n".join([
            "",
            "Command exited with code {}:".format(result.return_code),
            "  $ " + " ".join([str(c) for c in cmd]),
            "",
            "--- stdout ---",
            result.stdout,
            "--- stderr ---",
            result.stderr,
        ]))
    return result

def _install_linux(ctx, urls, version):
    ctx.report_progress("Downloading and unpacking tarball...")
    ctx.download_and_extract(
        urls["url"],
        sha256 = urls["sha"],
        output = "unpack",
        stripPrefix = version,
    )

    ctx.symlink("unpack/x86_64/", "sdk")

def _installed(ctx, sdk, name, watch = True):
    path = sdk.get_child(name)
    if watch and hasattr(ctx, "watch"):
        ctx.watch(path)
    return path.exists

_MACOS_ICDS = {
    "kosmickrisp": "share/vulkan/icd.d/libkosmickrisp_icd.json",
    "moltenvk": "share/vulkan/icd.d/MoltenVK_icd.json",
}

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
        for driver, path in _MACOS_ICDS.items()
        if _installed(ctx, sdk, path, watch = local)
    }

def _install_macos(ctx, urls, version):
    ctx.report_progress("Downloading installer...")
    ctx.download_and_extract(
        urls["url"],
        sha256 = urls["sha"],
        output = "installer",
    )

    # Install Vulkan components from terminal
    # See https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html
    #
    # The installer downloads components from internet, which Bazel can't really track.
    # And hence this gets invoked every time any dependent targets are built.
    #
    # To mitigate this, this will check if "sdk" symlink already exists, and if so, the
    # download will be skipped.
    #
    # This is not ideal and might need to be revisited in future, but it works.
    if not ctx.path("sdk").exists:
        ctx.report_progress("Running installer...")
        cmd = [
            "./installer/vulkansdk-macOS-{0}.app/Contents/MacOS/vulkansdk-macOS-{0}".format(version),
            "--root",
            ctx.path("unpack"),  # Warning: The installation path cannot be relative, please specify an absolute path.
            "--accept-licenses",
            "--default-answer",
            "--confirm-command",
            "install",
        ] + ctx.attr.macos_components
        _exec(ctx, cmd)

        # The Qt IFW installer sometimes exits 0 even when it produced nothing (e.g. when all
        # requested components fail to resolve — it prints "No components available" and returns
        # success). Verify the expected output landed before trusting the install.
        if not ctx.path("unpack/macOS").exists:
            fail("Vulkan SDK installer exited 0 but produced no output at unpack/macOS.")

        ctx.symlink("unpack/macOS/", "sdk")

_UNINSTALL_ROOT = "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall"

def _is_uninstall_key(key):
    # Qt IFW creates a GUID directly under the current user's Uninstall key.
    if not key.startswith(_UNINSTALL_ROOT + "\\{") or not key.endswith("}"):
        return False
    parts = key[len(_UNINSTALL_ROOT) + 2:-1].split("-")
    return (
        [len(p) for p in parts] == [8, 4, 4, 4, 12] and
        all([c in "0123456789abcdef" for c in "".join(parts).lower().elems()])
    )

def _registry_string(ctx, key, name):
    result = ctx.execute(["reg", "query", key, "/v", name])
    if result.return_code != 0:
        return None

    # Only accept a single REG_SZ from the requested key and value.
    lines = result.stdout.strip("\r\n").replace("\r\n", "\n").split("\n")
    prefix = "    {}    REG_SZ    ".format(name)
    if len(lines) != 2 or lines[0] != key or not lines[1].startswith(prefix):
        return None
    return lines[1][len(prefix):]

def cleanup_windows_sdk(ctx, sdk_path):
    """Remove duplicate Qt IFW registrations left by copy_only=1 installs.

    Args:
        ctx: Repository context.
        sdk_path: Absolute Windows path of the SDK being reinstalled.
    """

    # The search can match any value. Verify each candidate independently.
    result = ctx.execute(["reg", "query", _UNINSTALL_ROOT, "/s", "/f", sdk_path, "/d", "/e"])
    if result.return_code != 0:
        return

    for line in result.stdout.split("\n"):
        key = line.strip()
        if not _is_uninstall_key(key):
            continue
        if _registry_string(ctx, key, "Publisher") != "LunarG Inc.":
            continue
        name = _registry_string(ctx, key, "DisplayName")
        if name != "Vulkan SDK":
            version = _registry_string(ctx, key, "DisplayVersion")
            if not version or name != "Vulkan SDK " + version:
                continue
            parts = version.split(".")
            if len(parts) != 4 or not all([part.isdigit() for part in parts]):
                continue
        location = _registry_string(ctx, key, "InstallLocation")
        if location and location.lower() == sdk_path.lower():
            ctx.execute(["reg", "delete", key, "/f"])

def _install_windows(ctx, urls, host):
    ctx.report_progress("Downloading installer...")
    ctx.download(
        urls["url"],
        sha256 = urls["sha"],
        output = "installer.exe",
    )

    skip_rt = ctx.attr.windows_skip_runtime

    if not skip_rt:
        is_arm = host == "windows_arm64"

        ctx.report_progress("Downloading runtime...")
        rt_url = urls["runtime_url"]

        # The runtime version may differ from the SDK version (e.g. dot
        # releases like 1.4.341.1 reuse the 1.4.341.0 runtime).  Extract
        # the version that appears in the zip's directory name from the URL.
        rt_filename = rt_url.rsplit("/", 1)[-1]  # e.g. VulkanRT-X64-1.4.341.0-Components.zip
        rt_dirname = rt_filename.removesuffix(".zip")  # VulkanRT-X64-1.4.341.0-Components

        ctx.download_and_extract(
            rt_url,
            sha256 = urls["runtime_sha"],
            strip_prefix = "{}\\{}".format(
                rt_dirname,
                "" if is_arm else "x64",  # on x64 there is an additional x64 subdirectory
            ),
        )

    cleanup_windows_sdk(ctx, str(ctx.path("sdk")).replace("/", "\\"))

    # See https://vulkan.lunarg.com/doc/sdk/latest/windows/getting_started.html
    ctx.report_progress("Installing components...")

    cmd = [
        "cmd.exe",
        "/c",
        str(ctx.path("installer.exe")),
        "--root",
        ctx.path("sdk"),
        "--verbose",
        "--accept-licenses",
        "--default-answer",
        "--confirm-command",
        "install",
    ] + ctx.attr.windows_components + [
        # For completely unattended installation and modifications,
        # the command prompt must be run as administrator.
        # There is an option to only copy the SDK files and not perform any operations to the registry
        # such as setting up new layers, creating shortcuts, and adjustments to the system path.
        # For the copy only option, append copy_only=1 to the end of the command line installer executable.
        "copy_only=1",
    ]
    _exec(ctx, cmd)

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
        The host's download dictionary, or None for the bundled catalog.
    """
    if not any([getattr(attrs, key) for key in PLATFORMS]):
        return None

    downloads = getattr(attrs, host, None)
    if not downloads:
        fail("Missing custom SDK download for '{}'".format(host))

    required = ["url", "sha"]
    if host.startswith("windows_") and not attrs.windows_skip_runtime:
        required.extend(["runtime_url", "runtime_sha"])
    for key in required:
        if not downloads.get(key):
            fail("Custom SDK download for '{}' requires '{}'".format(host, key))
    return downloads

def _install_impl(ctx):
    version = normalize_version(ctx.attr.version)
    host, platform, cpu = resolve_platform(ctx)

    urls = mirror_downloads(host, ctx.attr)
    if urls == None:
        urls = find_exact(ctx, version).get(platform)
        if not urls:
            fail("Download URLs not found for platform {} and SDK {}".format(platform, version))

    icds = {}
    if repo_utils.is_linux(ctx):
        _install_linux(ctx, urls, version)

        # The Linux archive bundles both optional components.
        components = ["com.lunarg.vulkan.vma", "com.lunarg.vulkan.volk"]
    elif repo_utils.is_darwin(ctx):
        _install_macos(ctx, urls, version)
        components = ctx.attr.macos_components
        icds = macos_icds(ctx, ctx.path("sdk"))
        if "com.lunarg.vulkan.moltenvk" in components and "moltenvk" not in icds:
            fail("MoltenVK was requested, but Vulkan SDK {} did not install sdk/{}.".format(version, _MACOS_ICDS["moltenvk"]))
    else:
        # resolve_platform has already rejected hosts other than Linux, macOS and Windows.
        _install_windows(ctx, urls, host)
        components = ctx.attr.windows_components

    _write_sdk(
        ctx,
        cpu,
        has_vma = "com.lunarg.vulkan.vma" in components,
        has_volk = "com.lunarg.vulkan.volk" in components,
        skip_runtime = ctx.attr.windows_skip_runtime,
        icds = icds,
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
