"""
Module to resolve download URL and checksum from the provided SDK version.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")

def load_versions(ctx):
    """Load versions from versions.json file.

    This function reads and parses the versions.json file using the repository context.

    Args:
        ctx: Repository context (only available in repository rules).

    Returns:
        A dictionary of SDK versions with their download URLs and checksums.
    """
    versions_json = ctx.read(Label("//vulkan/private:versions.json"))
    versions_data = json.decode(versions_json)

    # Filter out metadata keys (e.g., "_latest_version") - only return actual SDK versions
    return {k: v for k, v in versions_data.items() if not k.startswith("_")}

# LunarG's Linux archive contains only x86_64 binaries.
_PLATFORMS = {
    "darwin_amd64": ("mac", "x86_64"),
    "darwin_arm64": ("mac", "aarch64"),
    "linux_amd64": ("linux", "x86_64"),
    "windows_amd64": ("windows", "x86_64"),
    "windows_arm64": ("warm", "aarch64"),
}

def resolve_platform(ctx):
    """Return the LunarG download key and the Bazel execution CPU for this host.

    Args:
        ctx: Repository context.

    Returns:
        A pair of platform and CPU names.
    """
    host = repo_utils.platform(ctx)
    if host not in _PLATFORMS:
        fail("Unsupported Vulkan SDK platform: {}".format(host))
    return _PLATFORMS[host]

def normalize_version(version):
    """
    Normalize SDK version string to ensure it has 4 components.

    Args:
        version: Version string in the format 'X.Y.Z' or 'X.Y.Z.W'
    Returns:
        Version as 'X.Y.Z.0' if only three components, else returns as-is."""
    parts = version.split(".")
    if len(parts) == 3:
        return version + ".0"

    return version

def find_exact(ctx, version):
    """
    Find exact record in the VERSIONS table from the provided version and OS/arch retrieved from the `ctx`

    Args:
        ctx: Repository context.
        version: exact version string to fetch info.

    Returns:
        A dictionary with URLs for each supported platform.
	Note: LunarG may release patch releases for certain platforms, so some platform entries might be missing.
    """
    versions = load_versions(ctx)
    platforms = versions.get(version, None)
    if not platforms:
        fail("Unsupported Vulkan SDK version: {}".format(version))

    return platforms
