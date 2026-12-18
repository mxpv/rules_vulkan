"""
Vulkan SDK installer.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")
load(":resolve.bzl", "find_exact", "normalize_os", "normalize_version")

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
    "urls": attr.string_dict(
        doc = """
            Custom URLs and SHA256 checksums for the Vulkan SDK.

            This allows using a custom mirror for Vulkan SDKs instead of LunarG. When not specified, the SDK
            is downloaded from the default LunarG mirrors using the bundled `versions.json`.

            A separate download URL and SHA256 checksum is required for each platform. LunarG currently uses
            the following platform keys:
            - `windows` - Windows x86-64
            - `warm` - Windows ARM64
            - `mac` - macOS
            - `linux` - Linux

            Each entry must provide `url` and `sha` fields. On Windows platforms, `runtime_url` and
            `runtime_sha` can be used to provide URLs for the Vulkan runtime package.

            Example:
            ```bazel
            custom_urls = {
                "linux": {
                    "url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/linux/vulkansdk-linux-x86_64-1.4.313.0.tar.xz",
                    "sha": "4e957b66ade85eeaee95932aa7e3b45aea64db373c58a5eaefc8228cc71445c2",
                },
                "mac": {
                    "url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/mac/vulkansdk-macos-1.4.313.0.zip",
                    "sha": "782a966ef4d5d68acaa933ff45215df2e34f286df8f6077270202f218110dc20",
                },
                "windows": {
                    "url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/windows/vulkansdk-windows-X64-1.4.313.0.exe",
                    "sha": "b643ca8ab4aea5c47b9c4e021a0b33b3a13871bf1d8131e162a9e48c257c4694",
                    "runtime_url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/windows/VulkanRT-X64-1.4.313.0-Components.zip",
                    "runtime_sha": "e8d37913185142270a2bc1b3e1f8f498a4edf47405fddda666f2f38b30ca944b",
                },
                "warm": {
                    "url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/warm/vulkansdk-windows-ARM64-1.4.313.0.exe",
                    "sha": "b19a8683df982d302fec07c110962153f02a2e5cf1e5118ff72d8532aa5fc567",
                    "runtime_url": "https://sdk.lunarg.com/sdk/download/1.4.313.0/warm/VulkanRT-ARM64-1.4.313.0-Components.zip",
                    "runtime_sha": "6335a8d6b7ab85861025c2546f5f52384ff18a6d9346d350c2a0bf3b7524829a",
                },
            }
            ```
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
            """,
    ),
    "windows_skip_runtime": attr.bool(
        default = False,
        doc = """
            Do not download and install Vulkan runtime package (e.g. `vulkan-1.dll` dependency) on Windows.

            When `True`, the downloader will not put `vulkan-1.dll` into the repository root directory.

            This is useful if there is a system-wide Vulkan runtime already installed, otherwise this
            might lead to link/runtime issues when building CC targets.
            """,
    ),
}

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

def _install_linux(ctx, urls, version, attrs):
    ctx.report_progress("Downloading and unpacking tarball...")
    ctx.download_and_extract(
        urls["url"],
        sha256 = urls["sha"],
        output = "unpack",
        stripPrefix = version,
    )

    ctx.symlink("unpack/x86_64/", "sdk")

    attrs.update({
        "{os}": "linux",
        "{sdk_root}": str(ctx.path("sdk")),
    })

def _install_macos(ctx, urls, version, attrs):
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

    attrs.update({
        "{os}": "macos",
        "{sdk_root}": str(ctx.path("sdk")),
    })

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

def _install_windows(ctx, urls, _version, attrs):
    ctx.report_progress("Downloading installer...")
    ctx.download(
        urls["url"],
        sha256 = urls["sha"],
        output = "installer.exe",
    )

    skip_rt = ctx.attr.windows_skip_runtime

    if not skip_rt:
        is_arm = ctx.os.arch.startswith("arm")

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

    attrs.update({
        "{os}": "windows",
        "{sdk_root}": str(ctx.path("sdk")),
    })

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

def _add_optional_targets(attrs, components, is_linux = False):
    """Populates optional VMA and volk target substitutions based on requested components.

    On Linux, both targets are always included since the tarball bundles them. On Windows and macOS,
    they are only included when the corresponding installer component is requested.

    Args:
        attrs: Template substitution dict to update.
        components: List of component identifiers requested for the current platform.
        is_linux: If True, all optional targets are included unconditionally.
    """
    if is_linux or "com.lunarg.vulkan.vma" in components:
        attrs["{vma_target}"] = _VMA_TARGET

    if is_linux or "com.lunarg.vulkan.volk" in components:
        attrs["{volk_target}"] = _VOLK_TARGET

def _install_impl(ctx):
    version = ctx.attr.version
    if not version:
        fail("Vulkan SDK version must be specified")
    version = normalize_version(version)

    # Fetch the list of download URLs for the provided SDK version
    urls = ctx.attr.urls
    if not urls:
        # Fetch URLs for known SDK versions
        urls = find_exact(ctx, version)

    # Fetch URLs for the current platform
    platform = normalize_os(ctx)
    urls = urls.get(platform, None)
    if not urls:
        fail("Download URLs not found for platform {} and SDK {}".format(platform, version))

    attrs = {
        "{os}": "",
        "{sdk_root}": "",
        "{vma_target}": "",
        "{volk_target}": "",
    }

    if repo_utils.is_linux(ctx):
        _install_linux(ctx, urls, version, attrs)
        _add_optional_targets(attrs, [], is_linux = True)
    elif repo_utils.is_darwin(ctx):
        _install_macos(ctx, urls, version, attrs)
        _add_optional_targets(attrs, ctx.attr.macos_components)
    elif repo_utils.is_windows(ctx):
        _install_windows(ctx, urls, version, attrs)
        _add_optional_targets(attrs, ctx.attr.windows_components)
    else:
        fail("Unsupported OS: {}".format(platform))

    ctx.template("BUILD", ctx.attr.build_file, executable = False, substitutions = attrs)

    # Generate env.bzl with SDK paths and environment variables to unlock access to validation layers.
    sdk_root = attrs["{sdk_root}"]
    if repo_utils.is_windows(ctx):
        layer_path = sdk_root + "/Bin"
    else:
        layer_path = sdk_root + "/share/vulkan/explicit_layer.d"

    # On macOS, the SDK bundles MoltenVK as the ICD. On Linux and Windows, ICDs come from the system.
    moltenvk_icd = sdk_root + "/share/vulkan/icd.d/MoltenVK_icd.json" if repo_utils.is_darwin(ctx) else ""

    ctx.file("env.bzl", content = "\n".join([
        '"""Auto-generated SDK environment."""',
        "",
        'VULKAN_SDK = "{}"'.format(sdk_root),
        'VALIDATION_LAYER_PATH = "{}"'.format(layer_path),
        'MOLTENVK_ICD = "{}"'.format(moltenvk_icd),
        "",
    ]))

install_sdk = repository_rule(
    implementation = _install_impl,
    doc = """
    Downloads and installs the Vulkan SDK for the current platform (Windows, Linux, macOS).

    These rely on command line installation described in "Getting started" docs on LunarG.
    - https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html
    """,
    attrs = dict(INSTALL_ATTRS, **{
        "build_file": attr.label(default = Label("//vulkan/private:template.BUILD")),
    }),
)
