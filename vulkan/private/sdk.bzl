"""
Vulkan SDK download and installation.

Changes to this file or to anything it loads invalidate every cached SDK, so keep it free of `load` statements and
generate targets in `install.bzl` instead.
"""

MACOS_ICDS = {
    "kosmickrisp": "share/vulkan/icd.d/libkosmickrisp_icd.json",
    "moltenvk": "share/vulkan/icd.d/MoltenVK_icd.json",
}

# Files that must exist after installing a component.
_COMPONENT_FILES = {
    "com.lunarg.vulkan.moltenvk": MACOS_ICDS["moltenvk"],
    "com.lunarg.vulkan.vma": "include/vma/vk_mem_alloc.h",
    "com.lunarg.vulkan.volk": "include/volk/volk.h",
}

def _exec(ctx, cmd):
    """Runs cmd and fails the repo rule on non-zero exit, dumping captured output to the log.

    When the bundled installer fails (e.g. LunarG HTTP is unreachable), `ctx.execute` does not
    mark the repo as broken on its own — so the rule keeps running and Bazel records the fetch as
    successful. The user then sees a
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

def _install_linux(ctx):
    ctx.report_progress("Downloading and unpacking tarball...")
    ctx.download_and_extract(
        ctx.attr.url,
        sha256 = ctx.attr.sha,
        output = "sdk",
        strip_prefix = ctx.attr.version + "/x86_64",
    )

def _install_macos(ctx):
    ctx.report_progress("Downloading installer...")
    ctx.download_and_extract(
        ctx.attr.url,
        sha256 = ctx.attr.sha,
        output = "installer",
    )

    # Install Vulkan components from terminal
    # See https://vulkan.lunarg.com/doc/view/1.3.283.0/mac/getting_started.html
    #
    # The installer downloads components from internet, which Bazel can't really track.
    ctx.report_progress("Running installer...")
    cmd = [
        "./installer/vulkansdk-macOS-{0}.app/Contents/MacOS/vulkansdk-macOS-{0}".format(ctx.attr.version),
        "--root",
        ctx.path("unpack"),  # Warning: The installation path cannot be relative, please specify an absolute path.
        "--accept-licenses",
        "--default-answer",
        "--confirm-command",
        "install",
    ] + ctx.attr.components
    _exec(ctx, cmd)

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
    """Remove Qt IFW registrations, which the installer creates even with copy_only=1.

    Args:
        ctx: Repository context.
        sdk_path: Absolute Windows path of the installed SDK.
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

def _install_windows(ctx):
    ctx.report_progress("Downloading installer...")
    ctx.download(
        ctx.attr.url,
        sha256 = ctx.attr.sha,
        output = "installer.exe",
    )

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
    ] + ctx.attr.components + [
        # For completely unattended installation and modifications,
        # the command prompt must be run as administrator.
        # There is an option to only copy the SDK files and not perform any operations to the registry
        # such as setting up new layers, creating shortcuts, and adjustments to the system path.
        # For the copy only option, append copy_only=1 to the end of the command line installer executable.
        "copy_only=1",
    ]
    _exec(ctx, cmd)

    # Bazel manages this directory, so don't list it among the installed apps.
    cleanup_windows_sdk(ctx, str(ctx.path("sdk")).replace("/", "\\"))

    # The installer expects to create the SDK directory, so add the runtime afterwards.
    if ctx.attr.runtime_url:
        is_arm = ctx.attr.host == "windows_arm64"

        ctx.report_progress("Downloading runtime...")
        rt_url = ctx.attr.runtime_url

        # The runtime version may differ from the SDK version (e.g. dot
        # releases like 1.4.341.1 reuse the 1.4.341.0 runtime).  Extract
        # the version that appears in the zip's directory name from the URL.
        rt_filename = rt_url.rsplit("/", 1)[-1]  # e.g. VulkanRT-X64-1.4.341.0-Components.zip
        rt_dirname = rt_filename.removesuffix(".zip")  # VulkanRT-X64-1.4.341.0-Components

        ctx.download_and_extract(
            rt_url,
            sha256 = ctx.attr.runtime_sha,
            output = "sdk/runtime",
            strip_prefix = "{}\\{}".format(
                rt_dirname,
                "" if is_arm else "x64",  # on x64 there is an additional x64 subdirectory
            ),
        )

def _sdk_impl(ctx):
    if ctx.attr.error:
        fail(ctx.attr.error)

    linux = ctx.attr.host.startswith("linux_")
    if linux:
        _install_linux(ctx)
    elif ctx.attr.host.startswith("darwin_"):
        _install_macos(ctx)
    else:
        _install_windows(ctx)

    # The Qt IFW installer sometimes exits 0 even when it produced nothing (e.g. when all
    # requested components fail to resolve — it prints "No components available" and returns
    # success). Verify the expected output landed before trusting the install.
    expected = ["include/vulkan/vulkan.h"] + [
        _COMPONENT_FILES[component]
        for component in ctx.attr.components
        if component in _COMPONENT_FILES
    ]
    missing = [path for path in expected if not ctx.path("sdk/" + path).exists]
    if missing:
        fail("Vulkan SDK {} did not install {}.".format(ctx.attr.version, ", ".join(missing)))

    ctx.file("BUILD")

    # Bazel shares reproducible repositories between workspaces through the repo contents cache. Only the Linux SDK
    # qualifies, as it's a single archive with a checksum. Other platforms run an installer.
    # Bazel 8.3 introduced repo_metadata. Earlier releases don't have this cache.
    if hasattr(ctx, "repo_metadata"):
        return ctx.repo_metadata(reproducible = linux)
    return None

sdk = repository_rule(
    implementation = _sdk_impl,
    doc = """
    Downloads the Vulkan SDK into the `sdk` directory without generating any targets. On Windows, the runtime goes to
    `sdk/runtime`.

    Bazel may share this repository between workspaces, so it must not contain files with absolute paths.
    `linked_sdk` generates those in a separate repository. The attributes are part of the cache key, so they
    describe only what to download on the current host.
    """,
    attrs = {
        "components": attr.string_list(doc = "Optional components to pass to the installer."),
        "error": attr.string(doc = "Reason why the SDK is unavailable. Reported only when the SDK is used."),
        "host": attr.string(doc = "Host OS and architecture, such as `linux_amd64`."),
        "runtime_sha": attr.string(doc = "SHA-256 of the Windows runtime."),
        "runtime_url": attr.string(doc = "Windows runtime URL. Leave empty to skip the runtime."),
        "sha": attr.string(doc = "SHA-256 of the SDK download."),
        "url": attr.string(doc = "SDK download URL."),
        "version": attr.string(doc = "SDK version with 4 components."),
    },
)
