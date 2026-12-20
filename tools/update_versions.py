#!/usr/bin/env python3

"""Update SDK downloads and checksums from LunarG's per-platform catalogs."""

import argparse
import json
import os
import re
import time
import urllib.error
import urllib.request
from email.utils import parsedate_to_datetime
from pathlib import Path

WORKSPACE = Path(os.environ.get("BUILD_WORKSPACE_DIRECTORY", Path(__file__).resolve().parents[1]))
VERSIONS_JSON_PATH = WORKSPACE / "vulkan/private/versions.json"
PLATFORMS = ["linux", "mac", "windows", "warm"]

# https://vulkan.lunarg.com/content/view/latest-sdk-version-api
VERSIONS_URL = "https://vulkan.lunarg.com/sdk/versions/{platform}.json"
CHECKSUM_URL = "https://sdk.lunarg.com/sdk/sha/{version}/{platform}/{file}.json?Human=true"
DOWNLOAD_URL = "https://sdk.lunarg.com/sdk/download/{version}/{platform}/{file}"
MAX_ATTEMPTS = 3


def version_tuple(version):
    return tuple(map(int, version.split(".")))


def make_sdk_name(plat, ver):
    if plat == "linux":
        return "vulkan_sdk.tar.xz"
    if plat == "mac":
        return "vulkan_sdk.zip"

    # LunarG's generic Windows installer alias fails on older releases.
    if version_tuple(ver) <= (1, 4, 309, 0):
        if plat == "windows":
            return f"VulkanSDK-{ver}-Installer.exe"
        return f"InstallVulkanARM64-{ver}.exe"
    return "vulkan_sdk.exe"


def make_rt_name(plat, ver):
    if plat == "windows" and version_tuple(ver) <= (1, 4, 309, 0):
        return f"VulkanRT-{ver}-Components.zip"
    arch = "X64" if plat == "windows" else "ARM64"
    return f"VulkanRT-{arch}-{ver}-Components.zip"


def retry_delay(retry_after, attempt):
    delay = 2**attempt
    if retry_after:
        if retry_after.isdigit():
            return max(delay, int(retry_after))
        try:
            return max(delay, parsedate_to_datetime(retry_after).timestamp() - time.time())
        except (ValueError, OverflowError):
            pass
    return delay


def fetch_json(url):
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    for attempt in range(MAX_ATTEMPTS):
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if error.code not in (403, 429, 500, 502, 503, 504) or attempt + 1 == MAX_ATTEMPTS:
                raise
            time.sleep(retry_delay(error.headers.get("Retry-After"), attempt))


def query(ver, plat, file):
    print(f"Fetching checksum for {ver} on {plat} for file {file}...")
    time.sleep(0.5)
    try:
        data = fetch_json(CHECKSUM_URL.format(version=ver, platform=plat, file=file))
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise

    if data.get("ok") is False and data.get("title") == "Not Found":
        return None
    if not data.get("file") or not re.fullmatch(r"[0-9a-fA-F]{64}", data.get("sha", "")):
        raise ValueError(f"Invalid checksum response for {file}")
    return DOWNLOAD_URL.format(version=ver, platform=plat, file=data["file"]), data["sha"]


def resolve_runtime(version, platform, resolved):
    runtime = query(version, platform, make_rt_name(platform, version))
    if runtime:
        return runtime

    # Dot releases sometimes ship without a separate runtime.
    base = version.rsplit(".", 1)[0] + ".0"
    if base != version:
        package = resolved.get(base, {}).get(platform)
        if package:
            return package["runtime_url"], package["runtime_sha"]
        runtime = query(base, platform, make_rt_name(platform, base))
        if runtime:
            return runtime
    raise ValueError(f"No runtime available for {platform} SDK {version}")


def resolve_package(version, platform, cached, resolved):
    package = dict(cached)
    if not package.get("url") or not package.get("sha"):
        sdk = query(version, platform, make_sdk_name(platform, version))
        if not sdk:
            raise ValueError(f"No checksum for listed {platform} SDK {version}")
        package["url"], package["sha"] = sdk

    if platform in ("windows", "warm") and not (package.get("runtime_url") and package.get("runtime_sha")):
        package["runtime_url"], package["runtime_sha"] = resolve_runtime(version, platform, resolved)

    return package


def available_sdks():
    platforms = {}
    for platform in PLATFORMS:
        versions = fetch_json(VERSIONS_URL.format(platform=platform))
        if not isinstance(versions, list) or not versions:
            raise ValueError(f"Invalid SDK version list for {platform}")
        for version in versions:
            if not re.fullmatch(r"\d+\.\d+\.\d+\.\d+", version):
                raise ValueError(f"Invalid {platform} SDK version: {version}")
            platforms.setdefault(version, []).append(platform)
    return platforms


def main():
    cached = json.loads(VERSIONS_JSON_PATH.read_text(encoding="utf-8"))
    platforms = available_sdks()
    versions = sorted(platforms, key=version_tuple, reverse=True)
    output = {version: {} for version in versions}

    # Resolve base releases first so patches can reuse their runtime checksums.
    for version in reversed(versions):
        for platform in platforms[version]:
            existing = cached.get(version, {}).get(platform, {})
            output[version][platform] = resolve_package(version, platform, existing, output)

    output["_latest_version"] = versions[0]
    if output == cached:
        print(f"SDK versions are up to date. Latest version: {versions[0]}")
        return

    # Publish only after every request and checksum has succeeded.
    temporary = VERSIONS_JSON_PATH.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(output, indent=2), encoding="utf-8", newline="\n")
    temporary.replace(VERSIONS_JSON_PATH)
    print(f"Saved {len(versions)} SDK versions. Latest version: {versions[0]}")


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__).parse_args()
    main()
