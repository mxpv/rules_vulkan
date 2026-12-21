#!/usr/bin/env bash

# Checks that two workspaces, which name the same SDK differently, use one unpacked copy.
# Requires the repo contents cache, which Bazel 9 enables by default.

set -o errexit -o nounset -o pipefail
shopt -s inherit_errexit

RULES_VULKAN=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
TMP=$(mktemp -d)

cleanup() {
    for name in first second; do
        (cd "$TMP/$name" && bazelisk --output_base="$TMP/$name-base" shutdown) || true
    done
    chmod -R u+w "$TMP"
    rm -rf "$TMP"
}
trap cleanup EXIT

# Fetches the SDK in a new workspace and prints the directory that holds its files.
fetch_sdk() {
    local name=$1
    mkdir "$TMP/$name"
    cd "$TMP/$name"
    cat > MODULE.bazel << EOF
bazel_dep(name = "rules_vulkan")
local_path_override(module_name = "rules_vulkan", path = "$RULES_VULKAN")

vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")
vulkan_sdk.toolchain(name = "$name", version = "1.4.313")
use_repo(vulkan_sdk, "$name")
EOF

    # Workspaces with the same output base would share the SDK even without the cache.
    bazelisk --output_base="$TMP/$name-base" fetch --repo="@$name" >&2
    realpath -e "$TMP/$name-base"/external/*"+$name/sdk"
}

first=$(fetch_sdk first)
second=$(fetch_sdk second)

if [[ "$first" != "$second" ]]; then
    printf "ERROR: The workspaces don't share the SDK:\n%s\n%s\n" "$first" "$second" >&2
    exit 1
fi
