#!/usr/bin/env python3

# Script to retrieve available SDK versions and file checksums
# based on https://vulkan.lunarg.com/content/view/latest-sdk-version-api

import argparse
import json
import os
import re
import time
import urllib.error
import urllib.request
from pathlib import Path

VERSIONS_URL = "https://vulkan.lunarg.com/sdk/versions.json"
WORKSPACE = Path(os.environ.get("BUILD_WORKSPACE_DIRECTORY", Path(__file__).resolve().parents[1]))
VERSIONS_JSON_PATH = WORKSPACE / "vulkan/private/versions.json"
PLATFORMS = ["linux", "mac", "windows", "warm"]

# Retrieve checksums.
# See "Get the SHA hash of the SDK file" in https://vulkan.lunarg.com/content/view/latest-sdk-version-api
CHECKSUM_URL = "https://sdk.lunarg.com/sdk/sha/{version}/{platform}/{file}.json?Human=true"
DOWNLOAD_URL = "https://sdk.lunarg.com/sdk/download/{version}/{platform}/{file}"


def version_tuple(version):
    return tuple(map(int, version.split(".")))


# Make package name for download.
# This takes into account name changes that happened in the past.
def make_sdk_name(plat, ver):
    match plat:
        case "linux":
            return "vulkan_sdk.tar.xz"
        case "mac":
            if version_tuple(ver) <= (1, 3, 290, 0):
                return f"vulkansdk-macos-{ver}.dmg"
            else:
                return "vulkan_sdk.zip"
        case "windows":
            if version_tuple(ver) <= (1, 4, 309, 0):
                return f"VulkanSDK-{ver}-Installer.exe"
            else:
                return f"vulkansdk-windows-X64-{ver}.exe"
        case "warm":
            if version_tuple(ver) <= (1, 4, 309, 0):
                return f"InstallVulkanARM64-{ver}.exe"
            else:
                return f"vulkansdk-windows-ARM64-{ver}.exe"
        case _:
            raise ValueError(f"Unknown platform: {plat}")


def base_version(ver):
    """Return the .0 base version for a dot release (e.g. 1.4.341.1 -> 1.4.341.0)."""
    parts = ver.split(".")
    parts[-1] = "0"
    return ".".join(parts)


def make_rt_name(plat, ver):
    template = "VulkanRT-X64-{}-Components.zip" if plat == "windows" else "VulkanRT-ARM64-{}-Components.zip"
    if version_tuple(ver) <= (1, 4, 309, 0) and plat == "windows":
        template = "VulkanRT-{}-Components.zip"
    elif version_tuple(ver) <= (1, 3, 296, 0) and plat == "warm":
        template = "VulkanRT-{}-Components.zip"

    return template.format(ver)


def query(ver, plat, file, max_retries=3, initial_delay=1.0):
    print(f"Fetching checksum for {ver} on {plat} for file {file}...")

    url = CHECKSUM_URL.format(version=ver, platform=plat, file=file)
    print(f"  URL: {url}")

    time.sleep(0.5)
    for attempt in range(max_retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                data = json.load(resp)
                break
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            if error.code not in (403, 429, 500, 502, 503, 504) or attempt + 1 == max_retries:
                raise
            time.sleep(initial_delay * 2**attempt)

    if isinstance(data, dict) and data.get("ok") is False and data.get("title") == "Not Found":
        return None

    if not data["file"] or not re.fullmatch(r"[0-9a-fA-F]{64}", data["sha"]):
        raise ValueError(f"Invalid checksum response for {file}")
    return DOWNLOAD_URL.format(version=ver, platform=plat, file=data["file"]), data["sha"]


def resolve_package(version, platform, cached):
    package = dict(cached)
    if not package.get("url") or not package.get("sha"):
        sdk = query(version, platform, make_sdk_name(platform, version))
        if not sdk:
            return None
        package["url"], package["sha"] = sdk

    if platform in ("windows", "warm") and not (package.get("runtime_url") and package.get("runtime_sha")):
        runtime = query(version, platform, make_rt_name(platform, version))
        # Dot releases may use their base release's runtime.
        base = base_version(version)
        if not runtime and base != version:
            runtime = query(base, platform, make_rt_name(platform, base))
        if not runtime:
            raise ValueError(f"No runtime available for {platform} SDK {version}")
        package["runtime_url"], package["runtime_sha"] = runtime

    return package


def main(retry_missing=False):
    request = urllib.request.Request(VERSIONS_URL, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(request, timeout=30) as response:
        versions = sorted(json.load(response), key=version_tuple, reverse=True)
    if not versions:
        raise ValueError("LunarG returned an empty SDK version list")

    cached = json.loads(VERSIONS_JSON_PATH.read_text(encoding="utf-8"))
    output = {}
    for version in versions:
        existing = cached.get(version, {})
        packages = {}
        # Some releases ship on only a subset of platforms. Repair incomplete
        # packages, but only probe absent platforms again when requested.
        platforms = PLATFORMS if retry_missing or not existing else existing
        for platform in platforms:
            package = resolve_package(version, platform, existing.get(platform, {}))
            if package:
                packages[platform] = package
        if not packages:
            raise ValueError(f"No SDK packages available for {version}")
        output[version] = packages

    output["_latest_version"] = versions[0]
    # Publish only after every request and checksum has succeeded.
    temporary = VERSIONS_JSON_PATH.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(output, indent=2), encoding="utf-8", newline="\n")
    temporary.replace(VERSIONS_JSON_PATH)
    print(f"Saved {len(versions)} SDK versions. Latest version: {versions[0]}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--retry-missing", action="store_true",
        help="Recheck missing platforms in previously cached releases.",
    )
    main(retry_missing=parser.parse_args().retry_missing)

