"""
Module to resolve download URL and checksum from the provided SDK version.
"""

load("@aspect_bazel_lib//lib:repo_utils.bzl", "repo_utils")

# LunarG's Linux archive contains only x86_64 binaries.
PLATFORMS = {
    "darwin_amd64": ("mac", "x86_64"),
    "darwin_arm64": ("mac", "aarch64"),
    "linux_amd64": ("linux", "x86_64"),
    "windows_amd64": ("windows", "x86_64"),
    "windows_arm64": ("warm", "aarch64"),
}

def resolve_platform(ctx):
    """Return the host, the LunarG download key and the Bazel execution CPU for this host.

    Args:
        ctx: Repository context.

    Returns:
        A tuple of host (as returned by repo_utils.platform), platform and CPU names.
    """
    host = repo_utils.platform(ctx)
    if host not in PLATFORMS:
        fail("Unsupported Vulkan SDK platform: {}".format(host))
    platform, cpu = PLATFORMS[host]
    return host, platform, cpu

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

def find_exact(ctx, version, platform):
    """
    Find the download for the provided version and platform in versions.json.

    Args:
        ctx: Repository or module extension context.
        version: exact version string to fetch info.
        platform: LunarG download key.

    Returns:
        A tuple of the download dictionary and an error, one of which is None.
        Note: LunarG may release patch releases for certain platforms, so some platform entries might be missing.
    """
    versions = json.decode(ctx.read(Label("//vulkan/private:versions.json")))

    # Metadata keys (e.g., "_latest_version") start with "_" and never match an SDK version.
    platforms = versions.get(version, None) if not version.startswith("_") else None
    if not platforms:
        return None, "Unsupported Vulkan SDK version: {}".format(version)
    if not platforms.get(platform):
        return None, "Download URLs not found for platform {} and SDK {}".format(platform, version)

    return platforms[platform], None
