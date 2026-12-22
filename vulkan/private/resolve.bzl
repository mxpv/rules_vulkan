"""
Resolves SDK versions and mirrors to downloads for the current host.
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

def _host_error(host):
    return None if host in PLATFORMS else "Unsupported Vulkan SDK platform: {}".format(host)

def resolve_cpu(ctx):
    """Return the Bazel execution CPU for SDK tools on this host.

    Args:
        ctx: Repository context.

    Returns:
        The CPU name from `@platforms//cpu`.
    """
    host = repo_utils.platform(ctx)
    error = _host_error(host)
    if error:
        fail(error)
    return PLATFORMS[host][1]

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

def _read_catalog(ctx):
    return json.decode(ctx.read(Label("//:versions.json")))

def _find_latest(ctx, platform):
    """Returns the newest version for the platform. LunarG releases some versions only for some platforms."""
    versions = [version for version, platforms in _read_catalog(ctx).items() if platform in platforms]
    return max(versions, key = lambda version: [int(part) for part in version.split(".")]) if versions else None

def find_exact(ctx, version, platform):
    """
    Find the download for the provided version and platform in versions.json.

    Args:
        ctx: Module extension context.
        version: exact version string to fetch info.
        platform: LunarG download key.

    Returns:
        A tuple of the download dictionary and an error, one of which is None.
        Note: LunarG may release patch releases for certain platforms, so some platform entries might be missing.
    """
    platforms = _read_catalog(ctx).get(version)
    if not platforms:
        return None, "Unsupported Vulkan SDK version: {}".format(version)
    if not platforms.get(platform):
        return None, "Download URLs not found for platform {} and SDK {}".format(platform, version)

    return platforms[platform], None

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
    if attrs.version == "latest":
        return None, "Custom SDK downloads require an exact version instead of 'latest'"

    return downloads, None

def resolve_download(ctx, attrs):
    """Find what to download for the current host.

    Args:
        ctx: Module extension context.
        attrs: SDK installation attributes.

    Returns:
        A dictionary with attributes for the `sdk` rule. Problems are stored in `error` instead of failing here,
        because the extension also evaluates SDKs that the build doesn't use.
    """
    version = normalize_version(attrs.version)
    host = repo_utils.platform(ctx)
    urls = None
    error = _host_error(host)
    if not error:
        urls, error = mirror_downloads(host, attrs)
    if not error and not urls:
        platform = PLATFORMS[host][0]
        if version == "latest":
            version = _find_latest(ctx, platform) or version
        urls, error = find_exact(ctx, version, platform)
    urls = urls or {}

    required = ["url", "sha"]
    components = []
    if host.startswith("windows_"):
        components = attrs.windows_components
        if not attrs.windows_skip_runtime:
            required.extend(["runtime_url", "runtime_sha"])
    elif host.startswith("darwin_"):
        components = attrs.macos_components

    # Files without a checksum must not end up in the shared cache.
    missing = [key for key in required if not urls.get(key)]
    if not error and missing:
        error = "Vulkan SDK {} download for '{}' is missing {}".format(version, host, ", ".join(missing))

    return dict(
        {key: urls.get(key, "") for key in required},
        components = components,
        error = error or "",
        host = host,
        version = version,
    )
